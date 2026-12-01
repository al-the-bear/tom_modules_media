#include "tom_media_extract_platform_plugin.h"

// This must be included before many other Windows headers.
#include <windows.h>

#include <mfapi.h>
#include <mferror.h>
#include <mfidl.h>
#include <mfreadwrite.h>
#include <propvarutil.h>
#include <shlwapi.h>
#include <wincodec.h>
#include <wrl/client.h>

#include <flutter/method_channel.h>
#include <flutter/plugin_registrar_windows.h>
#include <flutter/standard_method_codec.h>

#include <algorithm>
#include <cmath>
#include <condition_variable>
#include <cstdio>
#include <deque>
#include <functional>
#include <map>
#include <memory>
#include <mutex>
#include <optional>
#include <sstream>
#include <string>
#include <thread>
#include <vector>

// Sound and still frames out of media files with Media Foundation's Source
// Reader, which finds the demuxer and the decoders Windows has, on a thread
// of its own; readers stay open between calls under a handle.
//
// - Sound: decoded to 32-bit float at the track's own rate and channel
//   count, each block placed by its time; the Dart side mixes and resamples.
// - Frames: decoded to the position, the frame shown being the last one
//   that starts at or before it; Media Foundation counts an MP4's time from
//   its first frame's offset, which is read once and added. JPEG or PNG by
//   the Windows Imaging Component.

namespace tom_media_extract_platform {

namespace {

using flutter::EncodableList;
using flutter::EncodableMap;
using flutter::EncodableValue;
using Microsoft::WRL::ComPtr;

// A failure with the code the Dart side maps to a typed error.
struct Failure {
  std::string code;
  std::string message;
};

std::wstring Wide(const std::string& text) {
  if (text.empty()) {
    return std::wstring();
  }
  int size = MultiByteToWideChar(CP_UTF8, 0, text.data(),
                                 static_cast<int>(text.size()), nullptr, 0);
  std::wstring wide(size, L'\0');
  MultiByteToWideChar(CP_UTF8, 0, text.data(), static_cast<int>(text.size()),
                      wide.data(), size);
  return wide;
}

std::string Narrow(const std::wstring& wide) {
  if (wide.empty()) {
    return std::string();
  }
  int size = WideCharToMultiByte(CP_UTF8, 0, wide.data(),
                                 static_cast<int>(wide.size()), nullptr, 0,
                                 nullptr, nullptr);
  std::string text(size, '\0');
  WideCharToMultiByte(CP_UTF8, 0, wide.data(), static_cast<int>(wide.size()),
                      text.data(), size, nullptr, nullptr);
  return text;
}

std::string Lower(std::string text) {
  for (char& c : text) {
    c = static_cast<char>(tolower(static_cast<unsigned char>(c)));
  }
  return text;
}

std::string ContainerOf(const std::string& path) {
  size_t dot = path.find_last_of('.');
  std::string ext =
      dot == std::string::npos ? std::string() : Lower(path.substr(dot + 1));
  if (ext == "m4a" || ext == "m4v" || ext == "mp4") return "mp4";
  if (ext == "mov" || ext == "qt") return "mov";
  if (ext == "mkv") return "matroska";
  if (ext.empty()) return "unknown";
  return ext;
}

Failure Problem(const std::string& what, HRESULT hr) {
  std::ostringstream text;
  text << what << " (0x" << std::hex << static_cast<unsigned long>(hr) << ")";
  std::string code = "failed";
  if (hr == MF_E_UNSUPPORTED_BYTESTREAM_TYPE) {
    text << ": Windows has no reader for this container";
    code = "unsupported";
  } else if (hr == MF_E_TOPO_CODEC_NOT_FOUND || hr == MF_E_INVALIDMEDIATYPE ||
             hr == MF_E_INVALIDTYPE) {
    text << ": Windows has no decoder for this codec";
    code = "unsupported";
  } else if (hr == HRESULT_FROM_WIN32(ERROR_FILE_NOT_FOUND)) {
    code = "notFound";
  }
  return Failure{code, text.str()};
}

ComPtr<IMFSourceReader> OpenReader(const std::string& path,
                                   bool video_processing) {
  ComPtr<IMFAttributes> attributes;
  HRESULT hr = MFCreateAttributes(&attributes, 1);
  if (FAILED(hr)) {
    throw Problem("no attributes", hr);
  }
  if (video_processing) {
    attributes->SetUINT32(MF_SOURCE_READER_ENABLE_VIDEO_PROCESSING, TRUE);
  }
  ComPtr<IMFSourceReader> reader;
  hr = MFCreateSourceReaderFromURL(Wide(path).c_str(), attributes.Get(),
                                   &reader);
  if (FAILED(hr)) {
    throw Problem("Media Foundation cannot open the file (" +
                      ContainerOf(path) + ")",
                  hr);
  }
  return reader;
}

// The four characters of a subtype GUID's first field, or its number.
std::string SubtypeName(const GUID& subtype) {
  if (subtype == MFAudioFormat_AAC) return "aac";
  if (subtype == MFVideoFormat_H264) return "h264";
  if (subtype == MFVideoFormat_HEVC) return "hevc";
  char characters[5] = {0};
  bool printable = true;
  for (int i = 0; i < 4; i++) {
    char c = static_cast<char>((subtype.Data1 >> (8 * i)) & 0xff);
    if (c < 32 || c > 126) {
      printable = false;
    }
    characters[i] = c;
  }
  if (printable) {
    return Lower(characters);
  }
  std::ostringstream text;
  text << "0x" << std::hex << subtype.Data1;
  return text.str();
}

// " (<codec>)" for a stream's codec as the file names it, so a missing
// decoder (HEVC without the HEVC Video Extensions) says which; "" when the
// file does not say.
std::string CodecNote(IMFSourceReader* reader, DWORD stream) {
  ComPtr<IMFMediaType> native;
  GUID subtype;
  if (FAILED(reader->GetNativeMediaType(stream, 0, &native)) ||
      FAILED(native->GetGUID(MF_MT_SUBTYPE, &subtype))) {
    return "";
  }
  return " (" + SubtypeName(subtype) + ")";
}


const EncodableMap& Args(const EncodableValue* value) {
  static const EncodableMap empty;
  const auto* map = std::get_if<EncodableMap>(value);
  return map != nullptr ? *map : empty;
}

int64_t IntArg(const EncodableMap& args, const char* name, int64_t fallback) {
  auto found = args.find(EncodableValue(name));
  if (found == args.end()) return fallback;
  if (std::holds_alternative<int32_t>(found->second)) {
    return std::get<int32_t>(found->second);
  }
  if (std::holds_alternative<int64_t>(found->second)) {
    return std::get<int64_t>(found->second);
  }
  return fallback;
}

bool BoolArg(const EncodableMap& args, const char* name, bool fallback) {
  auto found = args.find(EncodableValue(name));
  if (found == args.end() || !std::holds_alternative<bool>(found->second)) {
    return fallback;
  }
  return std::get<bool>(found->second);
}

std::string StringArg(const EncodableMap& args, const char* name) {
  auto found = args.find(EncodableValue(name));
  if (found == args.end() ||
      !std::holds_alternative<std::string>(found->second)) {
    return std::string();
  }
  return std::get<std::string>(found->second);
}

std::string PathArg(const EncodableMap& args) {
  std::string path = StringArg(args, "path");
  if (path.empty()) throw Failure{"failed", "path is missing"};
  if (path.find("://") == std::string::npos &&
      GetFileAttributesW(Wide(path).c_str()) == INVALID_FILE_ATTRIBUTES) {
    throw Failure{"notFound", "there is no file at " + path};
  }
  return path;
}

EncodableValue Info(const std::string& path) {
  ComPtr<IMFSourceReader> reader = OpenReader(path, false);
  EncodableMap out;
  out[EncodableValue("container")] = EncodableValue(ContainerOf(path));
  WIN32_FILE_ATTRIBUTE_DATA attributes;
  if (GetFileAttributesExW(Wide(path).c_str(), GetFileExInfoStandard,
                           &attributes)) {
    out[EncodableValue("sizeBytes")] = EncodableValue(static_cast<int64_t>(
        (static_cast<uint64_t>(attributes.nFileSizeHigh) << 32) |
        attributes.nFileSizeLow));
  }
  PROPVARIANT duration;
  PropVariantInit(&duration);
  if (SUCCEEDED(reader->GetPresentationAttribute(
          static_cast<DWORD>(MF_SOURCE_READER_MEDIASOURCE), MF_PD_DURATION,
          &duration))) {
    out[EncodableValue("durationUs")] =
        EncodableValue(static_cast<int64_t>(duration.uhVal.QuadPart / 10));
  }
  PropVariantClear(&duration);
  ComPtr<IMFMediaType> video;
  bool has_video = SUCCEEDED(reader->GetNativeMediaType(
      static_cast<DWORD>(MF_SOURCE_READER_FIRST_VIDEO_STREAM), 0, &video));
  out[EncodableValue("hasVideo")] = EncodableValue(has_video);
  if (has_video) {
    UINT32 width = 0;
    UINT32 height = 0;
    MFGetAttributeSize(video.Get(), MF_MT_FRAME_SIZE, &width, &height);
    out[EncodableValue("width")] = EncodableValue(static_cast<int>(width));
    out[EncodableValue("height")] = EncodableValue(static_cast<int>(height));
    UINT32 numerator = 0;
    UINT32 denominator = 0;
    if (SUCCEEDED(MFGetAttributeRatio(video.Get(), MF_MT_FRAME_RATE,
                                      &numerator, &denominator)) &&
        denominator > 0) {
      out[EncodableValue("frameRate")] =
          EncodableValue(static_cast<double>(numerator) / denominator);
    }
    GUID subtype;
    if (SUCCEEDED(video->GetGUID(MF_MT_SUBTYPE, &subtype))) {
      out[EncodableValue("videoCodec")] = EncodableValue(SubtypeName(subtype));
    }
  }
  ComPtr<IMFMediaType> audio;
  bool has_audio = SUCCEEDED(reader->GetNativeMediaType(
      static_cast<DWORD>(MF_SOURCE_READER_FIRST_AUDIO_STREAM), 0, &audio));
  out[EncodableValue("hasAudio")] = EncodableValue(has_audio);
  if (has_audio) {
    out[EncodableValue("sampleRate")] = EncodableValue(static_cast<int>(
        MFGetAttributeUINT32(audio.Get(), MF_MT_AUDIO_SAMPLES_PER_SECOND, 0)));
    out[EncodableValue("channels")] = EncodableValue(static_cast<int>(
        MFGetAttributeUINT32(audio.Get(), MF_MT_AUDIO_NUM_CHANNELS, 0)));
    GUID subtype;
    if (SUCCEEDED(audio->GetGUID(MF_MT_SUBTYPE, &subtype))) {
      out[EncodableValue("audioCodec")] = EncodableValue(SubtypeName(subtype));
    }
  }
  if (!has_video && !has_audio) {
    throw Failure{"unsupported",
                  "Media Foundation finds no audio or video stream"};
  }
  return EncodableValue(out);
}

// The sound of a file, decoded to float at the track's own rate.
class AudioReader {
 public:
  AudioReader(const std::string& path, int64_t start_us) {
    reader_ = OpenReader(path, false);
    const DWORD stream =
        static_cast<DWORD>(MF_SOURCE_READER_FIRST_AUDIO_STREAM);
    reader_->SetStreamSelection(
        static_cast<DWORD>(MF_SOURCE_READER_ALL_STREAMS), FALSE);
    HRESULT hr = reader_->SetStreamSelection(stream, TRUE);
    if (FAILED(hr)) {
      throw Failure{"unsupported",
                    "the file has no audio stream Media Foundation can read"};
    }
    ComPtr<IMFMediaType> native;
    if (SUCCEEDED(reader_->GetNativeMediaType(stream, 0, &native))) {
      GUID subtype;
      if (SUCCEEDED(native->GetGUID(MF_MT_SUBTYPE, &subtype)) &&
          subtype == MFAudioFormat_AAC) {
        aac_ = true;
        track_rate_ = static_cast<int>(MFGetAttributeUINT32(
            native.Get(), MF_MT_AUDIO_SAMPLES_PER_SECOND, 0));
      }
    }
    ComPtr<IMFMediaType> pcm;
    MFCreateMediaType(&pcm);
    pcm->SetGUID(MF_MT_MAJOR_TYPE, MFMediaType_Audio);
    pcm->SetGUID(MF_MT_SUBTYPE, MFAudioFormat_Float);
    pcm->SetUINT32(MF_MT_AUDIO_BITS_PER_SAMPLE, 32);
    hr = reader_->SetCurrentMediaType(stream, nullptr, pcm.Get());
    if (FAILED(hr)) {
      throw Problem("the audio cannot be decoded" + CodecNote(reader_.Get(), stream),
                    hr);
    }
    ReadFormat();
    if (start_us > 0) {
      PROPVARIANT position;
      InitPropVariantFromInt64(start_us * 10, &position);
      reader_->SetCurrentPosition(GUID_NULL, position);
      PropVariantClear(&position);
    }
  }

  int rate() const { return rate_; }
  int channels() const { return channels_; }

  // AAC's frame length at the rate decoded, on whose grid the blocks lie.
  std::optional<int> granule() const {
    if (!aac_ || track_rate_ == 0) return std::nullopt;
    return 1024 * rate_ / track_rate_;
  }

  // The next block of about `frames` frames; false at the end.
  bool Read(int frames, int64_t& position, std::vector<float>& samples) {
    const DWORD stream =
        static_cast<DWORD>(MF_SOURCE_READER_FIRST_AUDIO_STREAM);
    while (!ended_ &&
           pending_.size() < static_cast<size_t>(frames) * channels_ &&
           !split_) {
      DWORD flags = 0;
      LONGLONG time = 0;
      ComPtr<IMFSample> sample;
      HRESULT hr = reader_->ReadSample(stream, 0, nullptr, &flags, &time,
                                       &sample);
      if (FAILED(hr)) {
        throw Problem("reading the audio failed", hr);
      }
      if (flags & MF_SOURCE_READERF_CURRENTMEDIATYPECHANGED) {
        ReadFormat();
      }
      if (flags & MF_SOURCE_READERF_ENDOFSTREAM) {
        ended_ = true;
        break;
      }
      if (!sample) continue;
      ComPtr<IMFMediaBuffer> buffer;
      if (FAILED(sample->ConvertToContiguousBuffer(&buffer))) continue;
      BYTE* data = nullptr;
      DWORD length = 0;
      if (FAILED(buffer->Lock(&data, nullptr, &length))) continue;
      const float* values = reinterpret_cast<const float*>(data);
      const size_t count = length / sizeof(float);
      const int64_t at = static_cast<int64_t>(
          std::llround(static_cast<double>(time) * rate_ / 10000000.0));
      if (pending_.empty()) {
        pending_position_ = at;
        pending_.assign(values, values + count);
      } else if (std::llabs(at - (pending_position_ +
                                  static_cast<int64_t>(pending_.size()) /
                                      channels_)) > 1) {
        // Not contiguous: handed on after what is pending.
        split_ = true;
        split_position_ = at;
        split_samples_.assign(values, values + count);
      } else {
        pending_.insert(pending_.end(), values, values + count);
      }
      buffer->Unlock();
    }
    if (pending_.empty()) {
      if (!split_) return false;
      position = split_position_;
      samples.swap(split_samples_);
      split_ = false;
      return true;
    }
    position = pending_position_;
    samples.swap(pending_);
    pending_.clear();
    if (split_) {
      pending_position_ = split_position_;
      pending_.swap(split_samples_);
      split_ = false;
    }
    return true;
  }

 private:
  void ReadFormat() {
    ComPtr<IMFMediaType> current;
    reader_->GetCurrentMediaType(
        static_cast<DWORD>(MF_SOURCE_READER_FIRST_AUDIO_STREAM), &current);
    rate_ = static_cast<int>(MFGetAttributeUINT32(
        current.Get(), MF_MT_AUDIO_SAMPLES_PER_SECOND, rate_));
    channels_ = static_cast<int>(
        MFGetAttributeUINT32(current.Get(), MF_MT_AUDIO_NUM_CHANNELS,
                             channels_ > 0 ? channels_ : 2));
  }

  ComPtr<IMFSourceReader> reader_;
  int rate_ = 0;
  int channels_ = 0;
  bool aac_ = false;
  int track_rate_ = 0;
  bool ended_ = false;
  std::vector<float> pending_;
  int64_t pending_position_ = 0;
  bool split_ = false;
  int64_t split_position_ = 0;
  std::vector<float> split_samples_;
};

// Writes BGRA pixels as a JPEG or PNG, scaled to `max_width` when smaller.
std::vector<uint8_t> Encode(const uint8_t* pixels, UINT width, UINT height,
                            UINT stride, UINT max_width, bool png,
                            UINT& out_width, UINT& out_height) {
  ComPtr<IWICImagingFactory> factory;
  HRESULT hr = CoCreateInstance(CLSID_WICImagingFactory, nullptr,
                                CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&factory));
  if (FAILED(hr)) throw Problem("no imaging factory", hr);
  ComPtr<IWICBitmap> bitmap;
  hr = factory->CreateBitmapFromMemory(
      width, height, GUID_WICPixelFormat32bppBGR, stride, stride * height,
      const_cast<BYTE*>(pixels), &bitmap);
  if (FAILED(hr)) throw Problem("the frame cannot be wrapped", hr);
  ComPtr<IWICBitmapSource> source = bitmap;
  out_width = width;
  out_height = height;
  if (max_width > 0 && max_width < width) {
    out_width = max_width;
    out_height = height * max_width / width;
    ComPtr<IWICBitmapScaler> scaler;
    hr = factory->CreateBitmapScaler(&scaler);
    if (SUCCEEDED(hr)) {
      hr = scaler->Initialize(bitmap.Get(), out_width, out_height,
                              WICBitmapInterpolationModeFant);
    }
    if (FAILED(hr)) throw Problem("the frame cannot be scaled", hr);
    source = scaler;
  }
  ComPtr<IWICFormatConverter> converted;
  hr = factory->CreateFormatConverter(&converted);
  if (SUCCEEDED(hr)) {
    hr = converted->Initialize(source.Get(), GUID_WICPixelFormat24bppBGR,
                               WICBitmapDitherTypeNone, nullptr, 0.0,
                               WICBitmapPaletteTypeCustom);
  }
  if (FAILED(hr)) throw Problem("the frame cannot be converted", hr);
  ComPtr<IStream> stream;
  hr = CreateStreamOnHGlobal(nullptr, TRUE, &stream);
  ComPtr<IWICBitmapEncoder> encoder;
  if (SUCCEEDED(hr)) {
    hr = factory->CreateEncoder(
        png ? GUID_ContainerFormatPng : GUID_ContainerFormatJpeg, nullptr,
        &encoder);
  }
  if (SUCCEEDED(hr)) hr = encoder->Initialize(stream.Get(), WICBitmapEncoderNoCache);
  ComPtr<IWICBitmapFrameEncode> frame;
  ComPtr<IPropertyBag2> options;
  if (SUCCEEDED(hr)) hr = encoder->CreateNewFrame(&frame, &options);
  if (SUCCEEDED(hr) && !png) {
    PROPBAG2 option = {0};
    option.pstrName = const_cast<LPOLESTR>(L"ImageQuality");
    VARIANT value;
    VariantInit(&value);
    value.vt = VT_R4;
    value.fltVal = 0.8f;
    options->Write(1, &option, &value);
  }
  if (SUCCEEDED(hr)) hr = frame->Initialize(options.Get());
  if (SUCCEEDED(hr)) hr = frame->SetSize(out_width, out_height);
  if (SUCCEEDED(hr)) {
    WICPixelFormatGUID format = GUID_WICPixelFormat24bppBGR;
    hr = frame->SetPixelFormat(&format);
  }
  if (SUCCEEDED(hr)) hr = frame->WriteSource(converted.Get(), nullptr);
  if (SUCCEEDED(hr)) hr = frame->Commit();
  if (SUCCEEDED(hr)) hr = encoder->Commit();
  if (FAILED(hr)) throw Problem("the picture could not be written", hr);
  STATSTG stat = {0};
  stream->Stat(&stat, STATFLAG_NONAME);
  std::vector<uint8_t> bytes(static_cast<size_t>(stat.cbSize.QuadPart));
  LARGE_INTEGER zero = {0};
  stream->Seek(zero, STREAM_SEEK_SET, nullptr);
  ULONG read = 0;
  stream->Read(bytes.data(), static_cast<ULONG>(bytes.size()), &read);
  return bytes;
}

// Frames of one file, the reader kept open between them.
class FrameReader {
 public:
  explicit FrameReader(const std::string& path) {
    reader_ = OpenReader(path, true);
    const DWORD stream =
        static_cast<DWORD>(MF_SOURCE_READER_FIRST_VIDEO_STREAM);
    reader_->SetStreamSelection(
        static_cast<DWORD>(MF_SOURCE_READER_ALL_STREAMS), FALSE);
    HRESULT hr = reader_->SetStreamSelection(stream, TRUE);
    if (FAILED(hr)) {
      throw Failure{"unsupported",
                    "the file has no video stream Media Foundation can read"};
    }
    ComPtr<IMFMediaType> rgb;
    MFCreateMediaType(&rgb);
    rgb->SetGUID(MF_MT_MAJOR_TYPE, MFMediaType_Video);
    rgb->SetGUID(MF_MT_SUBTYPE, MFVideoFormat_RGB32);
    hr = reader_->SetCurrentMediaType(stream, nullptr, rgb.Get());
    if (FAILED(hr)) {
      throw Problem("the video cannot be decoded" + CodecNote(reader_.Get(), stream),
                    hr);
    }
    // Media Foundation counts an MP4's time from its first frame's offset
    // (two frames with B-frames): read once, added to every position.
    DWORD flags = 0;
    ComPtr<IMFSample> first;
    LONGLONG time = 0;
    hr = reader_->ReadSample(stream, 0, nullptr, &flags, &time, &first);
    if (FAILED(hr)) throw Problem("reading the video failed", hr);
    first_ = first ? time : 0;
  }

  EncodableValue Frame(int64_t time_us, bool exact, int max_width, bool png) {
    const DWORD stream =
        static_cast<DWORD>(MF_SOURCE_READER_FIRST_VIDEO_STREAM);
    const LONGLONG target = time_us * 10 + first_;
    PROPVARIANT position;
    InitPropVariantFromInt64(target, &position);
    HRESULT hr = reader_->SetCurrentPosition(GUID_NULL, position);
    PropVariantClear(&position);
    if (FAILED(hr)) throw Problem("the video cannot be positioned", hr);
    // After a seek the reader starts at the key frame before the position:
    // the answer when a key frame is enough. Otherwise the frames are
    // decoded until one starts after the position; the one before it is
    // the frame shown.
    ComPtr<IMFSample> chosen;
    LONGLONG chosen_time = 0;
    while (true) {
      DWORD flags = 0;
      LONGLONG time = 0;
      ComPtr<IMFSample> sample;
      hr = reader_->ReadSample(stream, 0, nullptr, &flags, &time, &sample);
      if (FAILED(hr)) throw Problem("reading the video failed", hr);
      if (sample) {
        if (!exact) {
          chosen = sample;
          chosen_time = time;
          break;
        }
        // Half a millisecond of slack: WebM and Matroska keep times in
        // whole milliseconds.
        if (time > target + 5000 && chosen) break;
        chosen = sample;
        chosen_time = time;
      }
      if (flags & MF_SOURCE_READERF_ENDOFSTREAM) break;
    }
    if (!chosen) throw Failure{"failed", "no frame at that time"};
    ComPtr<IMFMediaType> current;
    reader_->GetCurrentMediaType(stream, &current);
    UINT32 width = 0;
    UINT32 height = 0;
    MFGetAttributeSize(current.Get(), MF_MT_FRAME_SIZE, &width, &height);
    LONG stride = static_cast<LONG>(MFGetAttributeUINT32(
        current.Get(), MF_MT_DEFAULT_STRIDE, width * 4));
    ComPtr<IMFMediaBuffer> buffer;
    hr = chosen->ConvertToContiguousBuffer(&buffer);
    if (FAILED(hr)) throw Problem("the frame has no buffer", hr);
    BYTE* data = nullptr;
    DWORD length = 0;
    hr = buffer->Lock(&data, nullptr, &length);
    if (FAILED(hr)) throw Problem("the frame cannot be read", hr);
    const UINT row = width * 4;
    std::vector<uint8_t> pixels(static_cast<size_t>(row) * height);
    const UINT source_row = static_cast<UINT>(stride < 0 ? -stride : stride);
    for (UINT y = 0; y < height; y++) {
      // A negative stride means the rows are stored bottom up.
      const UINT from = stride < 0 ? height - 1 - y : y;
      if (static_cast<size_t>(from) * source_row + row <= length) {
        memcpy(pixels.data() + static_cast<size_t>(y) * row,
               data + static_cast<size_t>(from) * source_row, row);
      }
    }
    buffer->Unlock();
    UINT out_width = 0;
    UINT out_height = 0;
    std::vector<uint8_t> bytes =
        Encode(pixels.data(), width, height, row,
               max_width > 0 ? static_cast<UINT>(max_width) : 0, png,
               out_width, out_height);
    EncodableMap out;
    out[EncodableValue("bytes")] = EncodableValue(bytes);
    out[EncodableValue("timeUs")] =
        EncodableValue(static_cast<int64_t>((chosen_time - first_) / 10));
    out[EncodableValue("width")] = EncodableValue(static_cast<int>(out_width));
    out[EncodableValue("height")] =
        EncodableValue(static_cast<int>(out_height));
    return EncodableValue(out);
  }

 private:
  ComPtr<IMFSourceReader> reader_;
  LONGLONG first_ = 0;
};

void PutWavHeader(FILE* file, uint32_t data_bytes, int rate, int channels) {
  uint8_t header[44];
  auto put32 = [&header](int at, uint32_t value) {
    for (int i = 0; i < 4; i++) {
      header[at + i] = static_cast<uint8_t>((value >> (8 * i)) & 0xff);
    }
  };
  auto put16 = [&header](int at, uint32_t value) {
    header[at] = static_cast<uint8_t>(value & 0xff);
    header[at + 1] = static_cast<uint8_t>((value >> 8) & 0xff);
  };
  memcpy(header, "RIFF", 4);
  put32(4, 36 + data_bytes);
  memcpy(header + 8, "WAVEfmt ", 8);
  put32(16, 16);
  put16(20, 1);
  put16(22, channels);
  put32(24, rate);
  put32(28, rate * channels * 2);
  put16(32, channels * 2);
  put16(34, 16);
  memcpy(header + 36, "data", 4);
  put32(40, data_bytes);
  fseek(file, 0, SEEK_SET);
  fwrite(header, 1, sizeof(header), file);
}

struct WavFile {
  FILE* file = nullptr;
  uint64_t bytes = 0;
};

using Result = std::unique_ptr<flutter::MethodResult<EncodableValue>>;

// A job's outcome, posted to the platform thread.
struct Outcome {
  std::shared_ptr<flutter::MethodResult<EncodableValue>> result;
  std::optional<EncodableValue> value;
  Failure failure;
};

UINT OutcomeMessage() {
  static UINT message =
      RegisterWindowMessageW(L"tom_media_extract_platform.outcome");
  return message;
}

}  // namespace

// The worker: one thread, one queue; COM and Media Foundation started on it.
class Worker {
 public:
  Worker() : thread_([this] { Run(); }) {}

  ~Worker() {
    {
      std::lock_guard<std::mutex> lock(mutex_);
      stopping_ = true;
    }
    wake_.notify_one();
    thread_.join();
  }

  void Post(std::function<void()> job) {
    {
      std::lock_guard<std::mutex> lock(mutex_);
      jobs_.push_back(std::move(job));
    }
    wake_.notify_one();
  }

 private:
  void Run() {
    CoInitializeEx(nullptr, COINIT_MULTITHREADED);
    MFStartup(MF_VERSION);
    while (true) {
      std::function<void()> job;
      {
        std::unique_lock<std::mutex> lock(mutex_);
        wake_.wait(lock, [this] { return stopping_ || !jobs_.empty(); });
        if (stopping_ && jobs_.empty()) break;
        job = std::move(jobs_.front());
        jobs_.pop_front();
      }
      job();
    }
    MFShutdown();
    CoUninitialize();
  }

  std::mutex mutex_;
  std::condition_variable wake_;
  std::deque<std::function<void()>> jobs_;
  bool stopping_ = false;
  std::thread thread_;
};

// The state the jobs share: only the worker thread touches it.
struct State {
  int next_handle = 1;
  std::map<int, std::unique_ptr<AudioReader>> audio;
  std::map<int, std::unique_ptr<FrameReader>> frames;
  std::map<int, WavFile> wav;
};

namespace {

EncodableValue Run(State& state, const std::string& method,
                   const EncodableMap& args) {
  if (method == "capabilities") {
    EncodableMap out;
    out[EncodableValue("requirements")] = EncodableValue(EncodableList());
    return EncodableValue(out);
  }
  if (method == "stage") {
    auto found = args.find(EncodableValue("bytes"));
    if (found == args.end() ||
        !std::holds_alternative<std::vector<uint8_t>>(found->second)) {
      throw Failure{"failed", "bytes are missing"};
    }
    const auto& bytes = std::get<std::vector<uint8_t>>(found->second);
    std::string name = StringArg(args, "name");
    std::replace(name.begin(), name.end(), '/', '_');
    std::replace(name.begin(), name.end(), '\\', '_');
    wchar_t folder[MAX_PATH];
    GetTempPathW(MAX_PATH, folder);
    std::wstring dir = std::wstring(folder) + L"tom_media_extract_platform";
    CreateDirectoryW(dir.c_str(), nullptr);
    GUID guid;
    CoCreateGuid(&guid);
    wchar_t id[64];
    swprintf(id, 64, L"%08lx%04x", guid.Data1, guid.Data2);
    std::wstring file = dir + L"\\" + id + L"_" + Wide(name.empty() ? "media" : name);
    FILE* out = nullptr;
    _wfopen_s(&out, file.c_str(), L"wb");
    if (out == nullptr) throw Failure{"failed", "cannot write the staged file"};
    fwrite(bytes.data(), 1, bytes.size(), out);
    fclose(out);
    EncodableMap answer;
    answer[EncodableValue("path")] = EncodableValue(Narrow(file));
    return EncodableValue(answer);
  }
  if (method == "info") return Info(PathArg(args));
  const int handle = static_cast<int>(IntArg(args, "handle", 0));
  if (method == "audioOpen") {
    auto reader = std::make_unique<AudioReader>(PathArg(args),
                                                IntArg(args, "startUs", 0));
    EncodableMap out;
    const int id = state.next_handle++;
    out[EncodableValue("handle")] = EncodableValue(id);
    out[EncodableValue("sampleRate")] = EncodableValue(reader->rate());
    out[EncodableValue("channels")] = EncodableValue(reader->channels());
    if (reader->granule()) {
      out[EncodableValue("granule")] = EncodableValue(*reader->granule());
    }
    // What Media Foundation's times include (measured, doc/extract_guide.md):
    // in MP4 and QuickTime the sound track's media start when its edit list
    // has more than one entry (an empty edit first), never the empty edit,
    // and times before the start clamped to 0; otherwise the container's own
    // times, the codec's priming or pre-skip not taken off. Its Opus decoder
    // cuts the first packet after a start or a seek to 648 of its 960
    // samples; the converter places that clipped block by the next one.
    out[EncodableValue("edits")] = EncodableValue("mediaStartIfSeveral");
    state.audio[id] = std::move(reader);
    return EncodableValue(out);
  }
  if (method == "audioRead") {
    auto found = state.audio.find(handle);
    if (found == state.audio.end()) {
      throw Failure{"failed", "the sound reader is closed"};
    }
    int64_t position = 0;
    std::vector<float> samples;
    EncodableMap out;
    if (found->second->Read(static_cast<int>(IntArg(args, "frames", 16000)),
                            position, samples)) {
      out[EncodableValue("position")] = EncodableValue(position);
      out[EncodableValue("samples")] = EncodableValue(samples);
    }
    return EncodableValue(out);
  }
  if (method == "audioClose") {
    state.audio.erase(handle);
    return EncodableValue();
  }
  if (method == "framesOpen") {
    auto reader = std::make_unique<FrameReader>(PathArg(args));
    const int id = state.next_handle++;
    state.frames[id] = std::move(reader);
    EncodableMap out;
    out[EncodableValue("handle")] = EncodableValue(id);
    return EncodableValue(out);
  }
  if (method == "frameAt") {
    auto found = state.frames.find(handle);
    if (found == state.frames.end()) {
      throw Failure{"failed", "the frame reader is closed"};
    }
    return found->second->Frame(IntArg(args, "timeUs", 0),
                                BoolArg(args, "exact", true),
                                static_cast<int>(IntArg(args, "maxWidth", 0)),
                                BoolArg(args, "png", false));
  }
  if (method == "framesClose") {
    state.frames.erase(handle);
    return EncodableValue();
  }
  if (method == "wavOpen") {
    std::string path = StringArg(args, "path");
    WavFile wav;
    _wfopen_s(&wav.file, Wide(path).c_str(), L"wb");
    if (wav.file == nullptr) throw Failure{"failed", "cannot write " + path};
    PutWavHeader(wav.file, 0, 16000, 1);
    const int id = state.next_handle++;
    state.wav[id] = wav;
    EncodableMap out;
    out[EncodableValue("handle")] = EncodableValue(id);
    return EncodableValue(out);
  }
  if (method == "wavWrite") {
    auto found = state.wav.find(handle);
    auto bytes = args.find(EncodableValue("bytes"));
    if (found == state.wav.end() || bytes == args.end()) {
      throw Failure{"failed", "the WAV file is closed"};
    }
    const auto& data = std::get<std::vector<uint8_t>>(bytes->second);
    fwrite(data.data(), 1, data.size(), found->second.file);
    found->second.bytes += data.size();
    return EncodableValue();
  }
  if (method == "wavClose") {
    auto found = state.wav.find(handle);
    EncodableMap out;
    int64_t size = 0;
    if (found != state.wav.end()) {
      PutWavHeader(found->second.file,
                   static_cast<uint32_t>(found->second.bytes),
                   static_cast<int>(IntArg(args, "sampleRate", 16000)),
                   static_cast<int>(IntArg(args, "channels", 1)));
      fclose(found->second.file);
      size = 44 + static_cast<int64_t>(found->second.bytes);
      state.wav.erase(found);
    }
    out[EncodableValue("size")] = EncodableValue(size);
    return EncodableValue(out);
  }
  throw Failure{"failed", "no method " + method};
}

}  // namespace

// static
void TomMediaExtractPlatformPlugin::RegisterWithRegistrar(
    flutter::PluginRegistrarWindows* registrar) {
  auto channel =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          registrar->messenger(), "tom_media_extract_platform",
          &flutter::StandardMethodCodec::GetInstance());

  auto plugin = std::make_unique<TomMediaExtractPlatformPlugin>(registrar);

  channel->SetMethodCallHandler(
      [plugin_pointer = plugin.get()](const auto& call, auto result) {
        plugin_pointer->HandleMethodCall(call, std::move(result));
      });

  registrar->AddPlugin(std::move(plugin));
}

TomMediaExtractPlatformPlugin::TomMediaExtractPlatformPlugin(
    flutter::PluginRegistrarWindows* registrar)
    : registrar_(registrar),
      worker_(std::make_unique<Worker>()),
      state_(std::make_unique<State>()) {
  // Outcomes of the worker come back to the platform thread as a message to
  // the top-level window.
  delegate_ = registrar_->RegisterTopLevelWindowProcDelegate(
      [](HWND, UINT message, WPARAM, LPARAM lparam) -> std::optional<LRESULT> {
        if (message != OutcomeMessage()) return std::nullopt;
        std::unique_ptr<Outcome> outcome(reinterpret_cast<Outcome*>(lparam));
        if (outcome->value) {
          outcome->result->Success(*outcome->value);
        } else {
          outcome->result->Error(outcome->failure.code,
                                 outcome->failure.message);
        }
        return 0;
      });
}

TomMediaExtractPlatformPlugin::~TomMediaExtractPlatformPlugin() {
  registrar_->UnregisterTopLevelWindowProcDelegate(delegate_);
  worker_.reset();
}

void TomMediaExtractPlatformPlugin::HandleMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& method_call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  std::shared_ptr<flutter::MethodResult<EncodableValue>> shared(
      std::move(result));
  const std::string method = method_call.method_name();
  const EncodableMap args = Args(method_call.arguments());
  HWND window = GetAncestor(registrar_->GetView()->GetNativeWindow(), GA_ROOT);
  State* state = state_.get();
  worker_->Post([state, method, args, shared, window] {
    auto outcome = std::make_unique<Outcome>();
    outcome->result = shared;
    try {
      outcome->value = Run(*state, method, args);
    } catch (const Failure& failure) {
      outcome->failure = failure;
    } catch (const std::exception& error) {
      outcome->failure = Failure{"failed", error.what()};
    }
    PostMessageW(window, OutcomeMessage(), 0,
                 reinterpret_cast<LPARAM>(outcome.release()));
  });
}

}  // namespace tom_media_extract_platform
