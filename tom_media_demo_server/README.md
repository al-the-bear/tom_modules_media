# tom_media_demo_server

The server of the Tom Media Demo's web build. It is a `tom_core_server`
application, BSD-3-Clause and not published. It serves three things from
one HTTPS origin:

- the demo's web build;
- a mirror of the demo's model files with CORS headers;
- the demo's storage on GitHub, using the server's own token.

A browser cannot do the last two by itself. GitHub's release downloads
carry no CORS headers, so a page may not fetch the sherpa-onnx models. And
a browser should not hold a GitHub token with write access.

## What it serves

| Path | What |
| --- | --- |
| `/` | the demo's web build (`flutter build web` of `tom_media_demo`), from `mediaDemo.webRoot` |
| `/models/<name>` | the model files of `models.json`, with `Access-Control-Allow-Origin: *` |
| `GET /v1/storage` | the place: `{description, repository, folder, maxObjectBytes}` |
| `GET /v1/storage/media` | `{paths}`: the sound and video files in the folder |
| `GET /v1/storage/file?path=<path>` | a file's bytes |
| `PUT /v1/storage/file?path=<path>` | writes the request body as the file: one commit |
| `DELETE /v1/storage/file?path=<path>` | removes the file |
| `/health` | 200 while it runs |

Nothing else is reachable. None of `tom_core_server`'s own endpoints
(files, preferences, SCIM, sync, ...) is reachable here. A storage path is
relative to the folder (`tom_media_demo/` of the repository). Each segment
is letters, digits, `.`, `_` and `-`, and may not start with a dot, so no
path leaves the folder.

**The model mirror.**
- `models.json` lists every download of the demo's catalogues: its name, the
  release URL, the size and the SHA-256, about 1.4 GB in all.
- A file is fetched from that URL the first time it is asked for, or at
  start with `prefetch: true`, so a browser never waits for GitHub.
- The file is kept in `cacheDirectory` only once its size and SHA-256 are
  the catalogue's. A file that is not is refused (502) and nothing is kept.
- Two requests for one file make one fetch.
- The list is written from the catalogues themselves by the demo's test
  `test/server_catalogue_test.dart`, and that test fails while the two
  differ. After a catalogue changes, regenerate it with
  `UPDATE_SERVER_CATALOGUE=true flutter test test/server_catalogue_test.dart`,
  run in `tom_media_demo`.

**The web build** finds the mirror and the storage on its own origin
(`/models/`, `/v1/storage`), with no `--dart-define`. Its Storage page says
it saves through the server, and asks for no token.

## Where the credential comes from

The GitHub token is the demo token of the public repository
`al-the-bear/tom_tsm_demo_vault`. It is the token the Tom Secrets Manager's
public demo vault carries: a fine-grained token for that one repository,
with contents read and write. It is read at start from the file
`mediaDemo.tokenFile`, else from the environment's `GITHUB_TOKEN`. It is
never logged and never sent to a browser.

On bigbeast the token is `/srv/docker/mediademo/github_token`
(root:65532, 0640). It is mounted read-only into the container.

The repository is public, so everything saved through the server can be
read by anyone.

## Who can reach it

On bigbeast it listens on the VPN address only: `https://10.8.0.1:47920/`.
ufw lets 47920/tcp in from `10.8.0.0/24` alone. The storage endpoints have
no protection beyond that network.

It serves HTTPS because a browser keeps the models and opens the microphone
only on a secure page. Without a `certificateChain` and `privateKey` of its
own, it uses `tom_core_server`'s self-signed development certificate (for
`localhost`): open the page once and accept the certificate. The server
warns at start that the development pair is in use.

## Running it

```text
dart run bin/tom_media_demo_server.dart config=server.yaml
```

- `server.example.yaml` lists every setting with its value on bigbeast:
  `tom_core_server`'s keys at the top (`host`, `port`, `logLevel`, `noSsl`,
  `certificateChain`, `privateKey`), the server's own under `mediaDemo:`
  (`repository`, `folder`, `webRoot`, `cacheDirectory`, `catalogue`,
  `tokenFile`, `prefetch`).
- The environment and `key=value` arguments override the file.
- `tom_media_demo_server health [config=<file>]` asks the running server's
  `/health` and exits 0 when it answers 200, else 1. It is the container's
  health check.

### In a container

The `Dockerfile` builds the image: the AOT bundle on `scratch` with the
Dart image's `/runtime` and `models.json`, running as uid 65532.

```text
docker build -t tom_media_demo_server .
```

Mount these at run time:

| Mount | What |
| --- | --- |
| `/config/server.yaml` | the configuration |
| `/config/github_token` | the token file |
| `/web` | the web build |
| `/data` | a volume for the model files (`cacheDirectory: /data/models`), owned by uid 65532 |

### On bigbeast

From mbp, by a person, once the change is committed and pushed:

```text
sysadm/big_beast_admin/mediademo/deploy.sh [--token-file <file>]
```

1. It builds the demo's web build from the committed source.
2. It copies the server's source and the web build to
   `/srv/docker/mediademo/`, writes `server.yaml` the first time, and
   installs the token from `--token-file` when given.
3. It builds the image, starts the container and checks that the
   container is healthy, listens on `10.8.0.1:47920` only, and answers
   `/health` and `/v1/storage`.

The container is started by hand and is not restarted on its own. After a
reboot of bigbeast, start it again with `docker compose up -d` in
`/srv/docker/mediademo`. The operations are in the server manual
`sysadm/big_beast_admin/manuals/25-mediademo.md`.

## Development

- `buildkit :reflectiongenerator` regenerates
  `bin/tom_media_demo_server.reflection.dart`, the reflection metadata of
  the configuration class and the storage service (configured in the
  `tom_reflection_generator:` section of `buildkit.yaml`). Run it after
  changing a reflected type; `buildkit :reflectiongenerator --check`
  verifies the file instead and writes nothing.
- `dart test`, or `testkit :test`, runs the tests:
  - `mirror_test.dart`: the mirror's verification by size and SHA-256, one
    fetch for concurrent requests, CORS, `models.json`;
  - `server_test.dart`: the whole server over HTTPS, its storage endpoints
    writing into an in-memory GitHub (`FakeGitHubServer`), refused paths,
    the unreachable framework endpoints, the health check;
  - `settings_test.dart`: the configuration and the token.

## License

BSD 3-Clause. See [LICENSE](LICENSE).
