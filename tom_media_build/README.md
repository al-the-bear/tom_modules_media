# tom_media_build

The manually driven CI of the Tom media modules: every package and example
analysed and tested, and the demo application built, strictly serially,
with every step's full log kept. A person starts it from the repository;
nothing schedules it.

```bash
./ci.sh :all        # every stage, in order, past any red
./ci.sh :analyze    # one stage (several may be named)
./ci.sh --help      # the stages
```

| Stage | What it does |
| --- | --- |
| `:analyze` | `pub get` and `analyze` in every `tom_media_*` package, every package's `example/`, the demo kit and the demo application |
| `:test` | every package or example suite that has one, one log each |
| `:demo` | `tom_media_demo` built for release for the host's desktop platform, and for the web |

The packages are found, not listed: every `tom_media_*` directory with a
`pubspec.yaml`, and its `example/`. Logs go to
`tom_media_build/testlog/<timestamp>/`; the last line of output is the
summary, and the exit code is non-zero when a step is red. Every `flutter`
call takes the workspace's flutter lock, so a run waits for another
session's flutter instead of colliding with it.

It runs on the workspace's CI framework, `package:tom_build_base/ci.dart`.

## License

BSD 3-Clause. See [LICENSE](LICENSE).
