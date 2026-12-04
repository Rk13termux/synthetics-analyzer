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
  static const String defaultAppId = '1089';

  late final TextEditingController _appIdController;
  late final TextEditingController _apiTokenController;
  late final SspSettings _settings;
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _appIdController = TextEditingController();
    _apiTokenController = TextEditingController();
    _load();
  }

  Future<void> _load() async {
    _settings = await SspSettings.create();
    _appIdController.text = _settings.appId;
    _apiTokenController.text = _settings.apiToken;
    if (!mounted) return;
    setState(() => _loading = false);
  }

  @override
  void dispose() {
    _appIdController.dispose();
    _apiTokenController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final rawAppId = _appIdController.text.trim();
    final appId = rawAppId.isEmpty ? defaultAppId : rawAppId; // numérico o string
    final apiToken = _apiTokenController.text.trim(); // NO loguear

    setState(() => _saving = true);
    await _settings.saveAllParams(<String, dynamic>{
      'appId': appId,
      'apiToken': apiToken,
    });
    // Aplicar al feed actual sin reconstruirlo
    widget.feedController.config.appId = appId;
    widget.feedController.config.apiToken = apiToken;
    // Reconectar con el nuevo app_id
    await widget.feedController.reConnect();
    if (!mounted) return;
    setState(() => _saving = false);

    // No mostrar API token
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Configuración Deriv guardada')),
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
                    'app_id de Deriv API v3 (numérico o string). Datos de mercado via canal publico.',
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _appIdController,
                    keyboardType: TextInputType.text,
                    decoration: const InputDecoration(
                      labelText: 'App ID de Deriv',
                      hintText: '1089',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _apiTokenController,
                    keyboardType: TextInputType.text,
                    obscureText: true,
                    autocorrect: false,
                    enableSuggestions: false,
                    decoration: const InputDecoration(
                      labelText: 'API token Deriv (opcional)',
                      hintText: 'no usado en el canal publico',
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
