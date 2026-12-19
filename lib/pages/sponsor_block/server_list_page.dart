import 'dart:async';

import 'package:dio/dio.dart';
import 'package:ex_piliplus/http/sponsor_block.dart';
import 'package:ex_piliplus/http/sponsor_block_servers.dart';
import 'package:ex_piliplus/services/sponsor_block_catalog_service.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:material_ui/material_ui.dart';

class SponsorBlockServerListPage extends StatefulWidget {
  const SponsorBlockServerListPage({super.key});

  @override
  State<SponsorBlockServerListPage> createState() =>
      _SponsorBlockServerListPageState();
}

class _SponsorBlockServerListPageState
    extends State<SponsorBlockServerListPage> {
  late List<String> _servers;
  late final SponsorBlockCatalogService _catalogService;
  final _latencies = <String, Duration?>{};
  final _tokens = <CancelToken>[];
  int _generation = 0;
  bool _saving = false;
  bool _catalogChangedDuringSave = false;

  @override
  void initState() {
    super.initState();
    _servers = Pref.blockServers;
    _catalogService = SponsorBlockCatalogService.instance;
    _catalogService.changes.addListener(_catalogChanged);
    unawaited(_measure());
  }

  void _catalogChanged() {
    if (!mounted) return;
    if (_saving) {
      _catalogChangedDuringSave = true;
      return;
    }
    _servers = Pref.blockServers;
    unawaited(_measure());
  }

  void _cancelMeasurements() {
    _generation++;
    for (final token in _tokens) {
      token.cancel();
    }
    _tokens.clear();
  }

  Future<void> _measure() async {
    _cancelMeasurements();
    final generation = _generation;
    final servers = _servers.toList();
    var next = 0;
    _latencies.clear();
    if (mounted) setState(() {});

    Future<void> worker() async {
      while (mounted && generation == _generation && next < servers.length) {
        final server = servers[next++];
        final token = CancelToken();
        _tokens.add(token);
        final duration = await SponsorBlock.measureServer(
          server,
          cancelToken: token,
        );
        _tokens.remove(token);
        if (!mounted || generation != _generation) return;
        setState(() => _latencies[server] = duration);
      }
    }

    await Future.wait([
      for (var index = 0; index < 4 && index < servers.length; index++)
        worker(),
    ]);
  }

  @override
  void dispose() {
    _catalogService.changes.removeListener(_catalogChanged);
    _cancelMeasurements();
    super.dispose();
  }

  Future<void> _save(
    List<String> servers, {
    Iterable<String> addedManually = const [],
    bool restoreDefaults = false,
  }) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await Pref.saveBlockServers(
        servers,
        addedManually: addedManually,
        restoreDefaults: restoreDefaults,
      );
      if (!mounted) return;
      setState(() => _servers = Pref.blockServers);
      unawaited(_measure());
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.commonSaveFailed)),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
        if (_catalogChangedDuringSave) {
          _catalogChangedDuringSave = false;
          _catalogChanged();
        }
      }
    }
  }

  Future<void> _add() async {
    final server = await showDialog<String>(
      context: context,
      builder: (context) => _AddServerDialog(servers: _servers),
    );
    if (server == null || !mounted) return;
    await _save([..._servers, server], addedManually: [server]);
  }

  Future<void> _toggleUploads(String server) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await Pref.setBlockServerWritable(
        server,
        !Pref.blockWritableServers.contains(server),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.commonSaveFailed)),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
        if (_catalogChangedDuringSave) {
          _catalogChangedDuringSave = false;
          _catalogChanged();
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.sponsorBlockServerAddress),
        actions: [
          IconButton(
            tooltip: l10n.commonRefresh,
            onPressed: _saving ? null : _measure,
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: l10n.commonAdd,
            onPressed: _saving ? null : _add,
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.only(
          bottom: 16 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          if (_servers.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 48),
              child: Column(
                children: [
                  Text(
                    l10n.sponsorBlockServersEmpty,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  TextButton.icon(
                    onPressed: _saving ? null : _add,
                    icon: const Icon(Icons.add),
                    label: Text(l10n.commonAdd),
                  ),
                  TextButton(
                    onPressed: _saving
                        ? null
                        : () => _save(
                            SponsorBlockServers.builtIn.toList(),
                            restoreDefaults: true,
                          ),
                    child: Text(l10n.sponsorBlockRestoreServers),
                  ),
                ],
              ),
            ),
          for (final server in _servers)
            ListTile(
              key: ValueKey('sponsor-block-server-$server'),
              title: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: server),
                    TextSpan(
                      text: _latencies.containsKey(server)
                          ? switch (_latencies[server]) {
                              final Duration duration =>
                                ' (${duration.inMilliseconds}ms)',
                              _ => ' (${l10n.sponsorBlockServerTimeout})',
                            }
                          : ' (${l10n.sponsorBlockMeasuringServer})',
                      style: TextStyle(
                        color: !_latencies.containsKey(server)
                            ? theme.colorScheme.onSurfaceVariant
                            : _latencies[server] == null
                            ? dark
                                  ? Colors.red.shade400
                                  : Colors.red.shade700
                            : dark
                            ? Colors.green.shade400
                            : Colors.green.shade700,
                      ),
                    ),
                  ],
                ),
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: Pref.blockWritableServers.contains(server)
                        ? '${l10n.sponsorBlockDisableUploads} $server'
                        : '${l10n.sponsorBlockAllowUploads} $server',
                    onPressed: _saving ? null : () => _toggleUploads(server),
                    isSelected: Pref.blockWritableServers.contains(server),
                    icon: const Icon(Icons.cloud_off_outlined),
                    selectedIcon: const Icon(Icons.cloud_upload_outlined),
                  ),
                  IconButton(
                    tooltip: '${l10n.commonDelete} $server',
                    onPressed: _saving
                        ? null
                        : () => _save([
                            for (final item in _servers)
                              if (item != server) item,
                          ]),
                    icon: const Icon(Icons.delete_outline),
                  ),
                ],
              ),
            ),
          if (_servers.isNotEmpty)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: _saving
                      ? null
                      : () => _save(
                          SponsorBlockServers.builtIn.toList(),
                          restoreDefaults: true,
                        ),
                  icon: const Icon(Icons.restore),
                  label: Text(l10n.sponsorBlockRestoreServers),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _AddServerDialog extends StatefulWidget {
  const _AddServerDialog({required this.servers});

  final List<String> servers;

  @override
  State<_AddServerDialog> createState() => _AddServerDialogState();
}

class _AddServerDialogState extends State<_AddServerDialog> {
  final _controller = TextEditingController();
  final _key = GlobalKey<FormFieldState<String>>();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    if (_key.currentState?.validate() != true) return;
    Navigator.of(context).pop(SponsorBlockServers.normalize(_controller.text));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      scrollable: true,
      title: Text(l10n.sponsorBlockAddServer),
      content: TextFormField(
        key: _key,
        controller: _controller,
        autofocus: true,
        autocorrect: false,
        keyboardType: TextInputType.url,
        textInputAction: TextInputAction.done,
        onFieldSubmitted: (_) => _submit(),
        decoration: InputDecoration(
          labelText: l10n.sponsorBlockServerAddress,
          hintText: 'https://server.example',
          errorMaxLines: 3,
        ),
        validator: (value) {
          final server = SponsorBlockServers.normalize(value ?? '');
          if (server == null) {
            return l10n.sponsorBlockServerAddressValidation;
          }
          if (widget.servers.contains(server)) {
            return l10n.sponsorBlockServerAlreadyAdded;
          }
          return null;
        },
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonCancel),
        ),
        TextButton(onPressed: _submit, child: Text(l10n.commonConfirm)),
      ],
    );
  }
}
