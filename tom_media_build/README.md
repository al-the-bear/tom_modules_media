# tom_media_build

The manually driven CI of the Tom media modules: every package and example
analysed and tested, the demo application built, and its release builds
made and published, strictly serially, with every step's full log kept. A
person starts it from the repository; nothing schedules it.

```bash
buildkit -p MEDBUILD :tool ci -- :all        # analyze, test and demo, in order, past any red
buildkit -p MEDBUILD :tool ci -- :analyze    # one stage (several may be named)
buildkit -p MEDBUILD :tool ci -- :release    # the demo's release builds this host makes
buildkit -p MEDBUILD :tool ci -- :publish    # those builds uploaded to the GitHub release
buildkit -p MEDBUILD :tool ci -- --help      # the stages
```

The tool is `bin/tom_media_build.dart`, the `ci` program of this package's
`buildkit.yaml`: buildkit compiles it on first use and runs it in this folder,
with the `dart` and `flutter` on the `PATH`; `buildkit ci` here runs `:all`.
The same command works on macOS, Linux and Windows.

| Stage | What it does |
| --- | --- |
| `:analyze` | `pub get` and `analyze` in every `tom_media_*` package, every package's `example/`, the demo kit and the demo application |
| `:test` | every package or example suite that has one, one log each |
| `:demo` | `tom_media_demo` built for release for the host's desktop platform, and for the web |
| `:release` | the demo's release builds this host makes, into `release/<version>/` (gitignored): on a Mac the macOS zip signed with the team's Developer ID, notarised and stapled (`buildkit -p MEDDEMO :package --only macos --sign`, the demo's `package: macos:`), the Android APK and the signed iOS build (checked, not kept); on Windows the Windows zip; on Linux the Linux tarball. Not part of `:all` |
| `:publish` | every file in `release/<version>/` uploaded to the GitHub release `tom_media_demo-v<version>` of `al-the-bear/tom_modules_media` with `gh` (made when missing, files of the same name replaced). Not part of `:all` |

The packages are found, not listed: every `tom_media_*` directory with a
`pubspec.yaml`, and its `example/`. Logs go to
`tom_media_build/testlog/<timestamp>/`; the last line of output is the
summary, and the exit code is non-zero when a step is red. Every `flutter`
call takes the workspace's flutter lock, so a run waits for another
session's flutter instead of colliding with it.

It runs on the workspace's CI framework, `package:tom_build_base/ci.dart`.

The version of a release is the demo's pubspec version without its build
number. A release takes the three hosts: `:release` on a Mac, on Windows and
on Linux, the Windows and Linux files copied into the Mac's
`release/<version>/`, then `:publish` there. How each file is installed is
in `tom_media_demo/README.md`. No binary is committed.

## License

BSD 3-Clause. See [LICENSE](LICENSE).
