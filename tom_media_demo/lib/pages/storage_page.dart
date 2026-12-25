/// Where the demo opens and saves: a GitHub repository (with this device's
/// token; in a browser through the demo server and its token) or a folder
/// picked on this device (desktop), and where a save goes.
library;

import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_core_storage/tom_core_storage.dart'
    show TomToken, TomTokenListing;
import 'package:tom_credentials_ui/tom_credentials_ui.dart'
    show showTomTokenDialog;
import 'package:tom_media_demo_kit/tom_media_demo_kit.dart';

import '../storage/demo_tokens.dart';
import '../storage/storage_hub.dart';
import '../storage/storage_settings.dart';

class StoragePage extends StatefulWidget {
  const StoragePage({super.key, required this.hub});

  final StorageHub hub;

  @override
  State<StoragePage> createState() => _StoragePageState();
}

class _StoragePageState extends State<StoragePage> {
  late final TextEditingController _repository = TextEditingController(
    text: widget.hub.settings.repository,
  );
  bool? _hasToken;
  String _listing = '';

  StorageHub get _hub => widget.hub;

  @override
  void initState() {
    super.initState();
    unawaited(_readToken());
  }

  @override
  void dispose() {
    _repository.dispose();
    super.dispose();
  }

  Future<void> _readToken() async {
    final DemoTokens? t = _hub.tokens;
    if (t == null) return;
    final List<TomTokenListing> held = await t.listTokens();
    if (mounted) setState(() => _hasToken = held.isNotEmpty);
  }

  Future<void> _setToken() async {
    final TomToken? token = await showTomTokenDialog(
      context,
      host: 'github.com',
    );
    if (token == null) return;
    await _hub.tokens!.storeToken(token);
    await _readToken();
  }

  Future<void> _forgetToken() async {
    await _hub.tokens!.revokeToken('github.com');
    await _readToken();
  }

  Future<void> _pickFolder() async {
    final Uri? folder = await FilePicker.pickDirectory(
      dialogTitle: 'The folder the demo saves into',
    );
    // A desktop answers a file URI; the folder is kept as its path.
    if (folder != null && folder.scheme == 'file') {
      await _hub.useFolder(folder.toFilePath());
    }
  }

  Future<void> _list() async {
    final DemoStorage? storage = _hub.storage;
    if (storage == null) return;
    setState(() => _listing = 'Listing…');
    String text;
    try {
      final List<String> files = await storage.listMedia();
      text = files.isEmpty
          ? 'No sound or video files under ${storage.description} yet '
                '(reports and transcripts saved there are not listed).'
                '${_hub.settings.kind == StorageKind.folder && !_hub.throughServer ? ' Pick the folder that holds $demoStorageFolder, not a folder inside it.' : ''}'
          : '${files.length} media files: ${files.take(20).join(', ')}'
                '${files.length > 20 ? ', …' : ''}';
    } on Object catch (e) {
      text = 'Could not list: $e';
    }
    if (mounted) setState(() => _listing = text);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _hub,
    builder: (BuildContext context, _) {
      if (!_hub.available) {
        return const Padding(
          padding: EdgeInsets.all(16),
          child: Text(
            'This page has no storage: a browser opens and saves only when '
            'the demo server (tom_media_demo_server) served the page.',
          ),
        );
      }
      final StorageSettings s = _hub.settings;
      final DemoStorage? storage = _hub.storage;
      final TextTheme text = Theme.of(context).textTheme;
      return ListView(
        key: const Key('storage-page'),
        padding: const EdgeInsets.all(16),
        children: [
          if (_hub.throughServer)
            Text(
              'This page was served by the demo server: it opens and saves '
              "with the server's GitHub token, which the browser never "
              'holds. Everything saved there is as visible as the repository '
              'is: $defaultDemoRepository is public.',
              key: const Key('storage-through-server'),
              style: text.bodyMedium,
            )
          else if (_hub.folders)
            SegmentedButton<StorageKind>(
              segments: const [
                ButtonSegment(
                  value: StorageKind.github,
                  icon: Icon(Icons.cloud_outlined),
                  label: Text('GitHub'),
                ),
                ButtonSegment(
                  value: StorageKind.folder,
                  icon: Icon(Icons.folder_outlined),
                  label: Text('A folder on this device'),
                ),
              ],
              selected: {s.kind},
              onSelectionChanged: (Set<StorageKind> k) =>
                  unawaited(_hub.update(s.copyWith(kind: k.single))),
            )
          else
            Text(
              'On a phone the demo saves on GitHub.',
              style: text.bodyMedium,
            ),
          const SizedBox(height: 16),
          if (_hub.throughServer)
            const SizedBox.shrink()
          else if (s.kind == StorageKind.github || !_hub.folders) ...[
            TextField(
              key: const Key('storage-repository'),
              controller: _repository,
              decoration: InputDecoration(
                labelText: 'Repository (owner/name)',
                errorText: s.repositoryValid ? null : 'owner/name',
                helperText:
                    'Everything saved there is as visible as the repository '
                    'is: $defaultDemoRepository is public.',
                helperMaxLines: 3,
              ),
              onSubmitted: (String v) =>
                  unawaited(_hub.update(s.copyWith(repository: v.trim()))),
              onTapOutside: (_) => unawaited(
                _hub.update(s.copyWith(repository: _repository.text.trim())),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(switch (_hasToken) {
                    null => 'Reading the token…',
                    true =>
                      'A token for github.com is kept in this '
                          "device's secret store.",
                    false =>
                      'No token yet: it is asked for at the first '
                          'save or listing, or set here.',
                  }),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  key: const Key('storage-set-token'),
                  onPressed: _setToken,
                  child: Text(
                    _hasToken ?? false ? 'Replace the token' : 'Set the token',
                  ),
                ),
                if (_hasToken ?? false) ...[
                  const SizedBox(width: 8),
                  TextButton(
                    onPressed: _forgetToken,
                    child: const Text('Forget it'),
                  ),
                ],
              ],
            ),
          ] else
            Row(
              children: [
                Expanded(child: Text(s.folder ?? 'No folder picked yet.')),
                const SizedBox(width: 8),
                OutlinedButton(
                  key: const Key('storage-pick-folder'),
                  onPressed: _pickFolder,
                  child: const Text('Pick a folder'),
                ),
              ],
            ),
          if (_hub.folderNotice case final String notice) ...[
            const SizedBox(height: 8),
            Text(
              notice,
              key: const Key('storage-folder-notice'),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
          const SizedBox(height: 16),
          Text('Where things go', style: text.titleMedium),
          const SizedBox(height: 4),
          SelectableText(
            storage == null
                ? 'Nowhere yet: name a repository or pick a folder.'
                : 'Saves go to ${storage.description}${_hub.device}/'
                      '<date>/<time>_<name> (UTC). The whole chain opens '
                      'media from ${storage.description} and saves the '
                      'recording, the transcript (text, SRT, WebVTT) and the '
                      'analysis (JSON); the Checks page saves the reports.',
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              FilledButton.tonal(
                key: const Key('storage-list'),
                onPressed: storage == null ? null : _list,
                child: const Text('List the media there'),
              ),
              const SizedBox(width: 12),
              Expanded(child: Text(_listing)),
            ],
          ),
        ],
      );
    },
  );
}
