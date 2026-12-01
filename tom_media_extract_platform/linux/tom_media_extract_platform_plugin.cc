#include "include/tom_media_extract_platform/tom_media_extract_platform_plugin.h"

#include <flutter_linux/flutter_linux.h>
#include <gst/app/gstappsink.h>
#include <gst/gst.h>
#include <gst/pbutils/pbutils.h>
#include <gtk/gtk.h>
#include <sys/stat.h>

#include <cmath>
#include <cstdio>
#include <cstring>
#include <map>
#include <memory>
#include <string>
#include <vector>

// Sound and still frames out of media files with the system's GStreamer,
// loaded at run time (LGPL, installed, never bundled): `uridecodebin` finds
// the demuxer and decoders among the plugins the machine has, an `appsink`
// hands the result over. What opens is what those plugins cover; a missing
// one is named with GStreamer's own sentence.
//
// Every call runs on a thread of its own and answers on the main thread;
// readers stay open between calls under a handle.

#define TOM_MEDIA_EXTRACT_PLATFORM_PLUGIN(obj)                              \
  (G_TYPE_CHECK_INSTANCE_CAST((obj),                                        \
                              tom_media_extract_platform_plugin_get_type(), \
                              TomMediaExtractPlatformPlugin))

struct _TomMediaExtractPlatformPlugin {
  GObject parent_instance;
};

G_DEFINE_TYPE(TomMediaExtractPlatformPlugin, tom_media_extract_platform_plugin,
              g_object_get_type())

namespace {

const GstClockTime kWait = 30 * GST_SECOND;

// A failure with the code the Dart side maps to a typed error.
struct Failure {
  std::string code;
  std::string message;
};

std::string ToUri(const std::string& path) {
  if (path.find("://") != std::string::npos) return path;
  g_autofree gchar* uri = gst_filename_to_uri(path.c_str(), nullptr);
  return uri != nullptr ? uri : "";
}

std::string ContainerOf(const std::string& path) {
  size_t dot = path.find_last_of('.');
  std::string ext = dot == std::string::npos ? "" : path.substr(dot + 1);
  for (char& c : ext) c = static_cast<char>(g_ascii_tolower(c));
  if (ext == "m4a" || ext == "m4v" || ext == "mp4") return "mp4";
  if (ext == "mov" || ext == "qt") return "mov";
  if (ext == "mkv") return "matroska";
  if (ext.empty()) return "unknown";
  return ext;
}

// The first error on the pipeline's bus as a failure: `unsupported` when
// GStreamer misses a plug-in or cannot read the stream. A missing plug-in is
// named with GStreamer's description of it, after a fixed English sentence
// (GStreamer's own one is in the user's language).
Failure BusError(GstElement* pipeline, const char* fallback) {
  g_autoptr(GstBus) bus = gst_element_get_bus(pipeline);
  std::string missing;
  while (true) {
    g_autoptr(GstMessage) element =
        gst_bus_pop_filtered(bus, GST_MESSAGE_ELEMENT);
    if (element == nullptr) break;
    if (gst_is_missing_plugin_message(element)) {
      g_autofree gchar* description =
          gst_missing_plugin_message_get_description(element);
      if (description != nullptr) {
        missing += missing.empty() ? "" : ", ";
        missing += description;
      }
    }
  }
  g_autoptr(GstMessage) message = gst_bus_pop_filtered(bus, GST_MESSAGE_ERROR);
  std::string text = fallback;
  bool unsupported = false;
  if (message != nullptr) {
    g_autoptr(GError) error = nullptr;
    g_autofree gchar* debug = nullptr;
    gst_message_parse_error(message, &error, &debug);
    if (error != nullptr) {
      text = error->message;
      unsupported =
          error->domain == GST_CORE_ERROR || error->domain == GST_STREAM_ERROR;
    }
  }
  if (!missing.empty()) {
    return Failure{"unsupported", "GStreamer is missing a plug-in for this "
                                  "file: " + missing + " (" + text + ")"};
  }
  if (message == nullptr) return Failure{"failed", fallback};
  return Failure{unsupported ? "unsupported" : "failed", text};
}

bool Settle(GstElement* pipeline) {
  return gst_element_get_state(pipeline, nullptr, nullptr, kWait) !=
         GST_STATE_CHANGE_FAILURE;
}

bool HasPlugin(const char* name) {
  g_autoptr(GstPlugin) plugin =
      gst_registry_find_plugin(gst_registry_get(), name);
  return plugin != nullptr;
}

FlValue* Capabilities() {
  FlValue* out = fl_value_new_map();
  FlValue* requirements = fl_value_new_list();
  if (!HasPlugin("libav")) {
    fl_value_append_take(
        requirements,
        fl_value_new_string("gstreamer1.0-libav, for H.264, H.265 and AAC "
                            "(MP4, MOV and MKV files)"));
  }
  if (!HasPlugin("videoparsersbad")) {
    fl_value_append_take(
        requirements,
        fl_value_new_string("gstreamer1.0-plugins-bad, for the H.264 and "
                            "H.265 parsers"));
  }
  fl_value_set_string_take(out, "requirements", requirements);
  return out;
}

FlValue* Info(const std::string& path) {
  g_autoptr(GError) error = nullptr;
  g_autoptr(GstDiscoverer) discoverer = gst_discoverer_new(kWait, &error);
  if (discoverer == nullptr) throw Failure{"failed", error->message};
  g_autoptr(GstDiscovererInfo) info =
      gst_discoverer_discover_uri(discoverer, ToUri(path).c_str(), &error);
  if (info == nullptr) {
    throw Failure{"unsupported",
                  error != nullptr ? error->message : "GStreamer reads no stream"};
  }
  GstDiscovererResult result = gst_discoverer_info_get_result(info);
  if (result == GST_DISCOVERER_MISSING_PLUGINS) {
    std::string missing = "GStreamer is missing a plug-in for this file:";
    const gchar** details =
        gst_discoverer_info_get_missing_elements_installer_details(info);
    for (int i = 0; details != nullptr && details[i] != nullptr; i++) {
      missing += " ";
      missing += details[i];
    }
    throw Failure{"unsupported", missing};
  }
  if (result != GST_DISCOVERER_OK) {
    throw Failure{"unsupported",
                  error != nullptr ? error->message : "GStreamer reads no stream"};
  }
  FlValue* out = fl_value_new_map();
  fl_value_set_string_take(out, "container",
                           fl_value_new_string(ContainerOf(path).c_str()));
  struct stat st;
  if (stat(path.c_str(), &st) == 0) {
    fl_value_set_string_take(out, "sizeBytes", fl_value_new_int(st.st_size));
  }
  fl_value_set_string_take(
      out, "durationUs",
      fl_value_new_int(gst_discoverer_info_get_duration(info) / GST_USECOND));
  GList* videos = gst_discoverer_info_get_video_streams(info);
  GList* audios = gst_discoverer_info_get_audio_streams(info);
  fl_value_set_string_take(out, "hasVideo", fl_value_new_bool(videos != nullptr));
  fl_value_set_string_take(out, "hasAudio", fl_value_new_bool(audios != nullptr));
  if (videos != nullptr) {
    GstDiscovererVideoInfo* video = GST_DISCOVERER_VIDEO_INFO(videos->data);
    fl_value_set_string_take(
        out, "width", fl_value_new_int(gst_discoverer_video_info_get_width(video)));
    fl_value_set_string_take(
        out, "height",
        fl_value_new_int(gst_discoverer_video_info_get_height(video)));
    guint numerator = gst_discoverer_video_info_get_framerate_num(video);
    guint denominator = gst_discoverer_video_info_get_framerate_denom(video);
    if (denominator > 0 && numerator > 0) {
      fl_value_set_string_take(
          out, "frameRate",
          fl_value_new_float(static_cast<double>(numerator) / denominator));
    }
    g_autoptr(GstCaps) caps =
        gst_discoverer_stream_info_get_caps(GST_DISCOVERER_STREAM_INFO(video));
    if (caps != nullptr && gst_caps_get_size(caps) > 0) {
      fl_value_set_string_take(
          out, "videoCodec",
          fl_value_new_string(gst_structure_get_name(gst_caps_get_structure(caps, 0))));
    }
  }
  if (audios != nullptr) {
    GstDiscovererAudioInfo* audio = GST_DISCOVERER_AUDIO_INFO(audios->data);
    fl_value_set_string_take(
        out, "sampleRate",
        fl_value_new_int(gst_discoverer_audio_info_get_sample_rate(audio)));
    fl_value_set_string_take(
        out, "channels",
        fl_value_new_int(gst_discoverer_audio_info_get_channels(audio)));
    g_autoptr(GstCaps) caps =
        gst_discoverer_stream_info_get_caps(GST_DISCOVERER_STREAM_INFO(audio));
    if (caps != nullptr && gst_caps_get_size(caps) > 0) {
      fl_value_set_string_take(
          out, "audioCodec",
          fl_value_new_string(gst_structure_get_name(gst_caps_get_structure(caps, 0))));
    }
  }
  gst_discoverer_stream_info_list_free(videos);
  gst_discoverer_stream_info_list_free(audios);
  return out;
}

// A pipeline that stops in the NULL state when it goes away.
struct Pipeline {
  GstElement* pipeline = nullptr;
  GstAppSink* sink = nullptr;

  ~Pipeline() {
    if (pipeline != nullptr) {
      gst_element_set_state(pipeline, GST_STATE_NULL);
      gst_object_unref(pipeline);
    }
    if (sink != nullptr) gst_object_unref(sink);
  }

  void Build(const std::string& description) {
    g_autoptr(GError) error = nullptr;
    pipeline = gst_parse_launch(description.c_str(), &error);
    if (pipeline == nullptr) {
      throw Failure{"failed",
                    error != nullptr ? error->message : "the pipeline cannot be built"};
    }
    sink = GST_APP_SINK(gst_bin_get_by_name(GST_BIN(pipeline), "sink"));
  }
};

// Whether one of `bin`'s elements comes from a factory whose name holds
// both `part` and `also` (`also` may be empty).
bool HasElement(GstBin* bin, const char* part, const char* also) {
  bool found = false;
  GstIterator* elements = gst_bin_iterate_recurse(bin);
  GValue item = G_VALUE_INIT;
  while (gst_iterator_next(elements, &item) == GST_ITERATOR_OK) {
    GstElement* element = GST_ELEMENT(g_value_get_object(&item));
    GstElementFactory* factory = gst_element_get_factory(element);
    const gchar* name =
        factory != nullptr ? gst_plugin_feature_get_name(factory) : "";
    if (strstr(name, part) != nullptr && strstr(name, also) != nullptr) {
      found = true;
    }
    g_value_reset(&item);
  }
  g_value_unset(&item);
  gst_iterator_free(elements);
  return found;
}

// Whether `bin` decodes AAC: avdec_aac (libav), faad, fdkaacdec.
bool HasAacDecoder(GstBin* bin) { return HasElement(bin, "aac", "dec"); }

// The sound of a file through `uridecodebin`, converted to 32-bit float at
// the track's own rate and channel count; the Dart side mixes and resamples.
// The seek lands on whole decoded buffers with their own times (not clipped
// to the position), so that a container's millisecond times can be put on
// the codec's frame grid.
class AudioReader {
 public:
  AudioReader(const std::string& path, gint64 start_us) {
    g_autofree gchar* description = g_strdup_printf(
        "uridecodebin uri=\"%s\" expose-all-streams=false caps=\"audio/x-raw\" "
        "! audioconvert "
        "! audio/x-raw,format=F32LE,layout=interleaved "
        "! appsink name=sink sync=false",
        ToUri(path).c_str());
    pipeline_.Build(description);
    gst_element_set_state(pipeline_.pipeline, GST_STATE_PAUSED);
    if (!Settle(pipeline_.pipeline)) {
      throw BusError(pipeline_.pipeline, "GStreamer cannot decode the sound");
    }
    if (start_us > 0) {
      gst_element_seek_simple(pipeline_.pipeline, GST_FORMAT_TIME,
                              GST_SEEK_FLAG_FLUSH, start_us * GST_USECOND);
      Settle(pipeline_.pipeline);
    }
    g_autoptr(GstSample) preroll =
        gst_app_sink_try_pull_preroll(pipeline_.sink, kWait);
    if (preroll != nullptr) {
      GstCaps* caps = gst_sample_get_caps(preroll);
      if (caps != nullptr && gst_caps_get_size(caps) > 0) {
        GstStructure* structure = gst_caps_get_structure(caps, 0);
        gst_structure_get_int(structure, "channels", &channels_);
        gst_structure_get_int(structure, "rate", &rate_);
      }
    }
    aac_ = HasAacDecoder(GST_BIN(pipeline_.pipeline));
    mp4_ = HasElement(GST_BIN(pipeline_.pipeline), "qtdemux", "");
    gst_element_set_state(pipeline_.pipeline, GST_STATE_PLAYING);
  }

  // AAC's frame length, on whose grid the blocks lie; 0 for other codecs.
  int granule() const { return aac_ ? 1024 : 0; }

  // Whether the times are the container's own: in MP4 and QuickTime
  // (qtdemux) neither an edit list's media start nor its empty edit is
  // applied, and AAC keeps its priming in Matroska too; Opus's decoder
  // drops the pre-skip and its times start after it.
  bool own_times() const { return mp4_ || aac_; }

  int rate() const { return rate_; }
  int channels() const { return channels_; }

  // The next block of about `frames` frames; false at the end.
  bool Read(int frames, gint64& position, std::vector<float>& samples) {
    std::vector<float> pending;
    gint64 pending_position = 0;
    while (pending.size() < static_cast<size_t>(frames) * channels_) {
      g_autoptr(GstSample) sample = gst_app_sink_pull_sample(pipeline_.sink);
      if (sample == nullptr) {
        Failure error = BusError(pipeline_.pipeline, "");
        if (!error.message.empty()) throw error;
        break;
      }
      GstBuffer* buffer = gst_sample_get_buffer(sample);
      GstMapInfo map;
      if (!gst_buffer_map(buffer, &map, GST_MAP_READ)) continue;
      const float* values = reinterpret_cast<const float*>(map.data);
      const size_t count = map.size / sizeof(float);
      // After a seek GStreamer first hands out a clipped fragment of a
      // packet, stamped with the seek position: off the codec's grid, it
      // would put every block after it off by its length. It lies before
      // the range asked for, which starts 200 ms after the seek.
      if (!started_ && aac_ &&
          count < static_cast<size_t>(granule()) * channels_) {
        gst_buffer_unmap(buffer, &map);
        continue;
      }
      started_ = true;
      const gint64 at =
          GST_BUFFER_PTS_IS_VALID(buffer)
              ? static_cast<gint64>(std::llround(
                    static_cast<double>(GST_BUFFER_PTS(buffer)) * rate_ / GST_SECOND))
              : pending_position + static_cast<gint64>(pending.size()) / channels_;
      if (pending.empty()) pending_position = at;
      pending.insert(pending.end(), values, values + count);
      gst_buffer_unmap(buffer, &map);
    }
    if (pending.empty()) return false;
    position = pending_position;
    samples.swap(pending);
    return true;
  }

 private:
  Pipeline pipeline_;
  int rate_ = 44100;
  int channels_ = 2;
  bool aac_ = false;
  bool mp4_ = false;
  bool started_ = false;
};

// Frames of one file: a pipeline encoding JPEG or PNG at a width, kept open
// and built again when another width or format is asked for.
class FrameReader {
 public:
  explicit FrameReader(const std::string& path) : uri_(ToUri(path)) {
    container_ = ContainerOf(path);
    Open(0, false);
  }

  FlValue* Frame(gint64 time_us, bool exact, int max_width, bool png) {
    if (max_width != max_width_ || png != png_) Open(max_width, png);
    gint64 target = time_us;
    // The middle of the frame shown at the time is asked for: asked at a
    // frame's exact start GStreamer gives the frame before, in WebM and
    // Matroska (whole milliseconds) and at times in MP4.
    if (exact && frame_us_ > 0) {
      const gint64 index = (time_us + 1) / frame_us_;
      target = index * frame_us_ + frame_us_ / 2;
    }
    gst_element_seek_simple(
        pipeline_->pipeline, GST_FORMAT_TIME,
        static_cast<GstSeekFlags>(
            GST_SEEK_FLAG_FLUSH |
            (exact ? GST_SEEK_FLAG_ACCURATE
                   : (GST_SEEK_FLAG_KEY_UNIT | GST_SEEK_FLAG_SNAP_BEFORE))),
        target * GST_USECOND);
    Settle(pipeline_->pipeline);
    g_autoptr(GstSample) sample =
        gst_app_sink_try_pull_preroll(pipeline_->sink, kWait);
    if (sample == nullptr) {
      throw BusError(pipeline_->pipeline, "no frame at that time");
    }
    FlValue* out = fl_value_new_map();
    GstBuffer* buffer = gst_sample_get_buffer(sample);
    GstMapInfo map;
    if (gst_buffer_map(buffer, &map, GST_MAP_READ)) {
      fl_value_set_string_take(out, "bytes",
                               fl_value_new_uint8_list(map.data, map.size));
      gst_buffer_unmap(buffer, &map);
    }
    if (GST_BUFFER_PTS_IS_VALID(buffer)) {
      fl_value_set_string_take(out, "timeUs",
                               fl_value_new_int(GST_BUFFER_PTS(buffer) / GST_USECOND));
    }
    GstCaps* caps = gst_sample_get_caps(sample);
    gint width = 0;
    gint height = 0;
    if (caps != nullptr && gst_caps_get_size(caps) > 0) {
      GstStructure* structure = gst_caps_get_structure(caps, 0);
      gst_structure_get_int(structure, "width", &width);
      gst_structure_get_int(structure, "height", &height);
    }
    fl_value_set_string_take(out, "width", fl_value_new_int(width));
    fl_value_set_string_take(out, "height", fl_value_new_int(height));
    return out;
  }

 private:
  void Open(int max_width, bool png) {
    pipeline_ = std::make_unique<Pipeline>();
    max_width_ = max_width;
    png_ = png;
    // uridecodebin is left to expose every stream: told to stop at
    // `video/x-raw` it finds no decoder for H.264 or H.265. With the pixel
    // aspect ratio fixed, videoscale keeps the picture's proportions and
    // chooses the height for the width asked for.
    g_autofree gchar* scale =
        max_width > 0
            ? g_strdup_printf(
                  "! videoscale ! video/x-raw,width=%d,pixel-aspect-ratio=1/1 ",
                  max_width)
            : g_strdup("");
    g_autofree gchar* description = g_strdup_printf(
        "uridecodebin uri=\"%s\" ! videoconvert %s! %s ! appsink name=sink "
        "sync=false",
        uri_.c_str(), scale, png ? "pngenc" : "jpegenc quality=80");
    pipeline_->Build(description);
    gst_element_set_state(pipeline_->pipeline, GST_STATE_PAUSED);
    if (!Settle(pipeline_->pipeline)) {
      throw BusError(pipeline_->pipeline, "GStreamer cannot decode the video");
    }
    // The frame's length, from the first frame's duration.
    gint64 duration = 0;
    if (frame_us_ == 0) {
      g_autoptr(GstSample) preroll =
          gst_app_sink_try_pull_preroll(pipeline_->sink, kWait);
      if (preroll != nullptr) {
        GstBuffer* buffer = gst_sample_get_buffer(preroll);
        if (GST_BUFFER_DURATION_IS_VALID(buffer)) {
          duration = GST_BUFFER_DURATION(buffer) / GST_USECOND;
        }
      }
      frame_us_ = duration;
    }
  }

  std::string uri_;
  std::string container_;
  std::unique_ptr<Pipeline> pipeline_;
  int max_width_ = -1;
  bool png_ = false;
  gint64 frame_us_ = 0;
};

void PutWavHeader(FILE* file, guint32 data_bytes, int rate, int channels) {
  guint8 header[44];
  auto put32 = [&header](int at, guint32 value) {
    header[at] = value % 256;
    header[at + 1] = (value >> 8) % 256;
    header[at + 2] = (value >> 16) % 256;
    header[at + 3] = (value >> 24) % 256;
  };
  auto put16 = [&header](int at, guint16 value) {
    header[at] = value % 256;
    header[at + 1] = (value >> 8) % 256;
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
  guint64 bytes = 0;
};

// The state the jobs share: only the worker thread touches it.
struct State {
  int next_handle = 1;
  std::map<int, std::unique_ptr<AudioReader>> audio;
  std::map<int, std::unique_ptr<FrameReader>> frames;
  std::map<int, WavFile> wav;
};

gint64 IntArg(FlValue* args, const char* name, gint64 fallback) {
  FlValue* value = fl_value_lookup_string(args, name);
  if (value == nullptr || fl_value_get_type(value) != FL_VALUE_TYPE_INT) {
    return fallback;
  }
  return fl_value_get_int(value);
}

bool BoolArg(FlValue* args, const char* name, bool fallback) {
  FlValue* value = fl_value_lookup_string(args, name);
  if (value == nullptr || fl_value_get_type(value) != FL_VALUE_TYPE_BOOL) {
    return fallback;
  }
  return fl_value_get_bool(value);
}

std::string StringArg(FlValue* args, const char* name) {
  FlValue* value = fl_value_lookup_string(args, name);
  if (value == nullptr || fl_value_get_type(value) != FL_VALUE_TYPE_STRING) {
    return std::string();
  }
  return fl_value_get_string(value);
}

std::string PathArg(FlValue* args) {
  std::string path = StringArg(args, "path");
  if (path.empty()) throw Failure{"failed", "path is missing"};
  if (path.find("://") == std::string::npos &&
      !g_file_test(path.c_str(), G_FILE_TEST_EXISTS)) {
    throw Failure{"notFound", "there is no file at " + path};
  }
  return path;
}

FlValue* Run(State& state, const std::string& method, FlValue* args) {
  if (method == "capabilities") return Capabilities();
  if (method == "stage") {
    FlValue* bytes = fl_value_lookup_string(args, "bytes");
    if (bytes == nullptr || fl_value_get_type(bytes) != FL_VALUE_TYPE_UINT8_LIST) {
      throw Failure{"failed", "bytes are missing"};
    }
    std::string name = StringArg(args, "name");
    for (char& c : name) {
      if (c == '/') c = '_';
    }
    g_autofree gchar* folder =
        g_build_filename(g_get_tmp_dir(), "tom_media_extract_platform", nullptr);
    g_mkdir_with_parents(folder, 0700);
    g_autofree gchar* id = g_uuid_string_random();
    std::string file = std::string(folder) + "/" + id + "_" +
                       (name.empty() ? "media" : name);
    FILE* out = fopen(file.c_str(), "wb");
    if (out == nullptr) throw Failure{"failed", "cannot write " + file};
    fwrite(fl_value_get_uint8_list(bytes), 1, fl_value_get_length(bytes), out);
    fclose(out);
    FlValue* answer = fl_value_new_map();
    fl_value_set_string_take(answer, "path", fl_value_new_string(file.c_str()));
    return answer;
  }
  if (method == "info") return Info(PathArg(args));
  const int handle = static_cast<int>(IntArg(args, "handle", 0));
  if (method == "audioOpen") {
    auto reader =
        std::make_unique<AudioReader>(PathArg(args), IntArg(args, "startUs", 0));
    const int id = state.next_handle++;
    FlValue* out = fl_value_new_map();
    fl_value_set_string_take(out, "handle", fl_value_new_int(id));
    fl_value_set_string_take(out, "sampleRate", fl_value_new_int(reader->rate()));
    fl_value_set_string_take(out, "channels", fl_value_new_int(reader->channels()));
    if (reader->granule() > 0) {
      fl_value_set_string_take(out, "granule", fl_value_new_int(reader->granule()));
    }
    fl_value_set_string_take(
        out, "edits",
        fl_value_new_string(reader->own_times() ? "ignored" : "applied"));
    state.audio[id] = std::move(reader);
    return out;
  }
  if (method == "audioRead") {
    auto found = state.audio.find(handle);
    if (found == state.audio.end()) {
      throw Failure{"failed", "the sound reader is closed"};
    }
    gint64 position = 0;
    std::vector<float> samples;
    FlValue* out = fl_value_new_map();
    if (found->second->Read(static_cast<int>(IntArg(args, "frames", 16000)),
                            position, samples)) {
      fl_value_set_string_take(out, "position", fl_value_new_int(position));
      fl_value_set_string_take(
          out, "samples", fl_value_new_float32_list(samples.data(), samples.size()));
    }
    return out;
  }
  if (method == "audioClose") {
    state.audio.erase(handle);
    return fl_value_new_null();
  }
  if (method == "framesOpen") {
    auto reader = std::make_unique<FrameReader>(PathArg(args));
    const int id = state.next_handle++;
    state.frames[id] = std::move(reader);
    FlValue* out = fl_value_new_map();
    fl_value_set_string_take(out, "handle", fl_value_new_int(id));
    return out;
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
    return fl_value_new_null();
  }
  if (method == "wavOpen") {
    std::string path = StringArg(args, "path");
    WavFile wav;
    wav.file = fopen(path.c_str(), "wb");
    if (wav.file == nullptr) throw Failure{"failed", "cannot write " + path};
    PutWavHeader(wav.file, 0, 16000, 1);
    const int id = state.next_handle++;
    state.wav[id] = wav;
    FlValue* out = fl_value_new_map();
    fl_value_set_string_take(out, "handle", fl_value_new_int(id));
    return out;
  }
  if (method == "wavWrite") {
    auto found = state.wav.find(handle);
    FlValue* bytes = fl_value_lookup_string(args, "bytes");
    if (found == state.wav.end() || bytes == nullptr) {
      throw Failure{"failed", "the WAV file is closed"};
    }
    fwrite(fl_value_get_uint8_list(bytes), 1, fl_value_get_length(bytes),
           found->second.file);
    found->second.bytes += fl_value_get_length(bytes);
    return fl_value_new_null();
  }
  if (method == "wavClose") {
    auto found = state.wav.find(handle);
    gint64 size = 0;
    if (found != state.wav.end()) {
      PutWavHeader(found->second.file,
                   static_cast<guint32>(found->second.bytes),
                   static_cast<int>(IntArg(args, "sampleRate", 16000)),
                   static_cast<int>(IntArg(args, "channels", 1)));
      fclose(found->second.file);
      size = 44 + static_cast<gint64>(found->second.bytes);
      state.wav.erase(found);
    }
    FlValue* out = fl_value_new_map();
    fl_value_set_string_take(out, "size", fl_value_new_int(size));
    return out;
  }
  throw Failure{"failed", "no method " + method};
}

// A call waiting for its answer, carried from the worker to the main loop.
struct Job {
  FlMethodCall* call;
  FlMethodResponse* response = nullptr;
};

State* TheState() {
  static State* state = new State();
  return state;
}

GThreadPool* TheWorker();

gboolean Respond(gpointer data) {
  std::unique_ptr<Job> job(static_cast<Job*>(data));
  fl_method_call_respond(job->call, job->response, nullptr);
  g_object_unref(job->response);
  g_object_unref(job->call);
  return G_SOURCE_REMOVE;
}

void Work(gpointer data, gpointer) {
  Job* job = static_cast<Job*>(data);
  const gchar* method = fl_method_call_get_name(job->call);
  FlValue* args = fl_method_call_get_args(job->call);
  try {
    g_autoptr(FlValue) value = Run(*TheState(), method, args);
    job->response = FL_METHOD_RESPONSE(fl_method_success_response_new(value));
  } catch (const Failure& failure) {
    job->response = FL_METHOD_RESPONSE(fl_method_error_response_new(
        failure.code.c_str(), failure.message.c_str(), nullptr));
  } catch (const std::exception& error) {
    job->response = FL_METHOD_RESPONSE(
        fl_method_error_response_new("failed", error.what(), nullptr));
  }
  g_main_context_invoke(nullptr, Respond, job);
}

// One thread, so that the readers are touched by one thread only.
GThreadPool* TheWorker() {
  static GThreadPool* pool = g_thread_pool_new(Work, nullptr, 1, TRUE, nullptr);
  return pool;
}

}  // namespace

static void tom_media_extract_platform_plugin_handle_method_call(
    TomMediaExtractPlatformPlugin* self, FlMethodCall* method_call) {
  if (!gst_is_initialized()) gst_init(nullptr, nullptr);
  FlValue* args = fl_method_call_get_args(method_call);
  if (fl_value_get_type(args) != FL_VALUE_TYPE_MAP) {
    g_autoptr(FlMethodResponse) response = FL_METHOD_RESPONSE(
        fl_method_error_response_new("failed", "arguments are missing", nullptr));
    fl_method_call_respond(method_call, response, nullptr);
    return;
  }
  Job* job = new Job{FL_METHOD_CALL(g_object_ref(method_call))};
  g_thread_pool_push(TheWorker(), job, nullptr);
}

static void tom_media_extract_platform_plugin_dispose(GObject* object) {
  G_OBJECT_CLASS(tom_media_extract_platform_plugin_parent_class)->dispose(object);
}

static void tom_media_extract_platform_plugin_class_init(
    TomMediaExtractPlatformPluginClass* klass) {
  G_OBJECT_CLASS(klass)->dispose = tom_media_extract_platform_plugin_dispose;
}

static void tom_media_extract_platform_plugin_init(
    TomMediaExtractPlatformPlugin* self) {}

static void method_call_cb(FlMethodChannel* channel, FlMethodCall* method_call,
                           gpointer user_data) {
  TomMediaExtractPlatformPlugin* plugin =
      TOM_MEDIA_EXTRACT_PLATFORM_PLUGIN(user_data);
  tom_media_extract_platform_plugin_handle_method_call(plugin, method_call);
}

void tom_media_extract_platform_plugin_register_with_registrar(
    FlPluginRegistrar* registrar) {
  TomMediaExtractPlatformPlugin* plugin = TOM_MEDIA_EXTRACT_PLATFORM_PLUGIN(
      g_object_new(tom_media_extract_platform_plugin_get_type(), nullptr));

  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  g_autoptr(FlMethodChannel) channel =
      fl_method_channel_new(fl_plugin_registrar_get_messenger(registrar),
                            "tom_media_extract_platform", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(
      channel, method_call_cb, g_object_ref(plugin), g_object_unref);

  g_object_unref(plugin);
}
