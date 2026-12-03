import 'package:flutter/material.dart';

import '../core/deriv_feed.dart';
import '../services/sss_service.dart';

/// Pantalla de configuración: permite ingresar el app_id de Deriv API.
class SettingsPage extends StatefulWidget {
  final DerivFeedController feedController;

  const SettingsPage({super.key, required this.feedController});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  static const int defaultAppId = 1089;

  late final TextEditingController _appIdController;
  late final SspSettings _settings;
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _appIdController = TextEditingController();
    _load();
  }

  Future<void> _load() async {
    _settings = await SspSettings.create();
    _appIdController.text = _settings.appId.toString();
    if (!mounted) return;
    setState(() => _loading = false);
  }

  @override
  void dispose() {
    _appIdController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final raw = _appIdController.text.trim();
    final appId = int.tryParse(raw) ?? defaultAppId;

    setState(() => _saving = true);
    await _settings.saveAllParams(<String, dynamic>{'appId': appId});
    // Aplicar al feed actual sin reconstruirlo
    widget.feedController.config.appId = appId;
    // Reconectar con el nuevo app_id
    await widget.feedController.reConnect();
    if (!mounted) return;
    setState(() => _saving = false);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('App ID de Deriv guardado: $appId')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Configuración')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Deriv API',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Ingresa tu app_id de Deriv API v3. Por defecto 1089 (pruebas).',
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _appIdController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'App ID de Deriv',
                      hintText: '1089',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    onPressed: _saving ? null : _save,
                    icon: _saving
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.save),
                    label: const Text('Guardar'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: _saving
                        ? null
                        : () async {
                            final messenger = ScaffoldMessenger.of(context);
                            await widget.feedController.connect();
                            if (!mounted) return;
                            messenger.showSnackBar(
                              const SnackBar(content: Text('Reconectando al feed...')),
                            );
                          },
                    icon: const Icon(Icons.refresh),
                    label: const Text('Reconectar'),
                  ),
                ],
              ),
            ),
    );
  }
}
