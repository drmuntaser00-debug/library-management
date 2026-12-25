import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:provider/provider.dart';

import '../../data/repositories/study_cafe_repository.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/study_cafe_strings.dart';
import '../../services/study_cafe/study_ai_service.dart';
import '../../theme/app_spacing.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_page.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/app_text_field.dart';
import '../../widgets/primary_button.dart';
import '../../l10n/ui_strings.dart';

/// إعدادات الذكاء الاصطناعي لمكتبة المذاكرة:
/// معطّل (none) / محلي عبر سيرفر Rust (local) / سحابي Gemini أو OpenAI-compatible.
/// مفتاح API يُحفظ في التخزين الآمن للجهاز ولا يُكتب في قاعدة البيانات.
class StudyAiSettingsScreen extends StatefulWidget {
  const StudyAiSettingsScreen({super.key});

  @override
  State<StudyAiSettingsScreen> createState() => _StudyAiSettingsScreenState();
}

class _StudyAiSettingsScreenState extends State<StudyAiSettingsScreen> {
  static const FlutterSecureStorage _secureStorage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );
  static const String _apiKeyKey = 'study_ai_api_key';

  static const List<String> _providers = <String>[
    'none',
    'local',
    'cloud_gemini',
    'cloud_openai',
  ];

  final TextEditingController _baseUrl = TextEditingController();
  final TextEditingController _model = TextEditingController();
  final TextEditingController _prompt = TextEditingController();
  final TextEditingController _apiKey = TextEditingController();

  bool _loading = true;
  bool _saving = false;
  bool _testing = false;
  bool _hasStoredKey = false;
  String _provider = 'none';
  String? _result;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _baseUrl.dispose();
    _model.dispose();
    _prompt.dispose();
    _apiKey.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final repo = context.read<StudyCafeRepository>();
    const config = StudyAiConfig();
    final provider = await repo.getSetting(StudyCafeRepository.kAiProvider, config.provider);
    final base = await repo.getSetting(StudyCafeRepository.kAiBaseUrl, config.baseUrl);
    final model = await repo.getSetting(StudyCafeRepository.kAiModel, config.model);
    final prompt = await repo.getSetting(StudyCafeRepository.kAiPrompt, config.prompt);
    String? key;
    try {
      key = await _secureStorage.read(key: _apiKeyKey);
    } catch (_) {
      key = null;
    }
    if (!mounted) return;
    setState(() {
      _provider = _providers.contains(provider) ? provider : 'none';
      _baseUrl.text = base;
      _model.text = model;
      _prompt.text = prompt;
      _hasStoredKey = key != null && key.isNotEmpty;
      _loading = false;
    });
  }

  StudyAiConfig get _config => StudyAiConfig(
        provider: _provider,
        baseUrl: _baseUrl.text.trim(),
        model: _model.text.trim(),
        prompt: _prompt.text.trim().isEmpty
            ? const StudyAiConfig().prompt
            : _prompt.text.trim(),
      );

  Future<String> _effectiveKey() async {
    final typed = _apiKey.text.trim();
    if (typed.isNotEmpty) return typed;
    try {
      return await _secureStorage.read(key: _apiKeyKey) ?? '';
    } catch (_) {
      return '';
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final repo = context.read<StudyCafeRepository>();
    final config = _config;
    await repo.setSetting(StudyCafeRepository.kAiProvider, config.provider);
    await repo.setSetting(StudyCafeRepository.kAiBaseUrl, config.baseUrl);
    await repo.setSetting(StudyCafeRepository.kAiModel, config.model);
    await repo.setSetting(StudyCafeRepository.kAiPrompt, config.prompt);
    final typedKey = _apiKey.text.trim();
    if (typedKey.isNotEmpty) {
      try {
        await _secureStorage.write(key: _apiKeyKey, value: typedKey);
        _hasStoredKey = true;
        _apiKey.clear();
      } catch (_) {
        if (mounted) {
          setState(() => _saving = false);
          showAppSnackBar(
            context,
            studyCafeText(context.s, 'sc_ai_saved'),
            type: AppSnackType.warning,
          );
          return;
        }
      }
    }
    if (!mounted) return;
    setState(() => _saving = false);
    showAppSnackBar(
      context,
      studyCafeText(context.s, 'sc_ai_saved'),
      type: AppSnackType.success,
    );
  }

  Future<void> _clearKey() async {
    try {
      await _secureStorage.delete(key: _apiKeyKey);
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _hasStoredKey = false;
      _apiKey.clear();
    });
  }

  Future<void> _testConnection() async {
    setState(() {
      _testing = true;
      _result = null;
      _error = null;
    });
    final config = _config;
    final key = await _effectiveKey();
    try {
      final answer = await const StudyAiService().analyze(
        config: config,
        apiKey: key,
        input: 'اختبار اتصال قصير: اكتب كلمة "جاهز" فقط>',
      );
      if (!mounted) return;
      setState(() {
        _testing = false;
        _result = answer;
      });
    } on StudyAiException catch (e) {
      if (!mounted) return;
      setState(() {
        _testing = false;
        _error = e.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _testing = false;
        _error = '$e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = Theme.of(context).colorScheme;
    final needsKey = _provider == 'cloud_gemini' || _provider == 'cloud_openai';
    return AppPage(
      title: studyCafeText(strings, 'sc_ai_title'),
      body: AppContent(
        child: _loading
            ? const Padding(
                padding: EdgeInsets.all(AppSpacing.xl),
                child: Center(child: CircularProgressIndicator()),
              )
            : ListView(
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Icon(Icons.psychology_outlined, color: colors.primary),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          studyCafeText(strings, 'sc_ai_disabled'),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  DropdownButtonFormField<String>(
                    value: _provider,
                    decoration: InputDecoration(
                      labelText: studyCafeText(strings, 'sc_provider'),
                      border: const OutlineInputBorder(),
                    ),
                    items: <DropdownMenuItem<String>>[
                      for (final p in _providers)
                        DropdownMenuItem<String>(
                          value: p,
                          child: Text(studyCafeText(strings, _providerKey(p))),
                        ),
                    ],
                    onChanged: (value) {
                      if (value == null) return;
                      setState(() => _provider = value);
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AppTextField(
                    controller: _baseUrl,
                    label: studyCafeText(strings, 'sc_base_url'),
                    hint: _provider == 'local'
                        ? 'http://127.0.0.1:8090'
                        : _provider == 'cloud_gemini'
                            ? 'https://generativelanguage.googleapis.com/v1beta'
                            : 'https://api.openai.com/v1',
                    keyboardType: TextInputType.url,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AppTextField(
                    controller: _model,
                    label: studyCafeText(strings, 'sc_model'),
                    hint: _provider == 'cloud_gemini'
                        ? 'gemini-1.5-flash'
                        : _provider == 'cloud_openai'
                            ? 'gpt-4o-mini'
                            : '',
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AppTextField(
                    controller: _prompt,
                    label: studyCafeText(strings, 'sc_prompt'),
                    maxLines: 3,
                  ),
                  if (needsKey) ...<Widget>[
                    const SizedBox(height: AppSpacing.md),
                    AppTextField(
                      controller: _apiKey,
                      label: studyCafeText(strings, 'sc_api_key'),
                      hint: _hasStoredKey
                          ? tr('ai_key_saved')
                          : studyCafeText(strings, 'sc_api_key_hint'),
                      obscure: true,
                      suffixIcon: _hasStoredKey
                          ? IconButton(
                              tooltip: studyCafeText(strings, 'sc_delete'),
                              icon: const Icon(Icons.delete_outline),
                              onPressed: _clearKey,
                            )
                          : null,
                    ),
                    if (_hasStoredKey)
                      Padding(
                        padding: const EdgeInsets.only(top: AppSpacing.xs),
                        child: Text(
                          studyCafeText(strings, 'sc_api_key_hint'),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                  ],
                  const SizedBox(height: AppSpacing.lg),
                  AppPrimaryButton(
                    label: studyCafeText(strings, 'sc_save_settings'),
                    icon: Icons.save_outlined,
                    expanded: true,
                    loading: _saving,
                    onPressed: _save,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  AppPrimaryButton(
                    label: studyCafeText(strings, 'sc_test_analyze'),
                    icon: Icons.bolt_outlined,
                    expanded: true,
                    loading: _testing,
                    onPressed: (_provider == 'none' || _testing) ? null : _testConnection,
                  ),
                  if (_result != null) ...<Widget>[
                    const SizedBox(height: AppSpacing.lg),
                    AppCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            studyCafeText(strings, 'sc_analyze_result'),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          SelectableText(_result ?? ''),
                        ],
                      ),
                    ),
                  ],
                  if (_error != null) ...<Widget>[
                    const SizedBox(height: AppSpacing.lg),
                    AppCard(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Icon(Icons.error_outline, color: Theme.of(context).colorScheme.error),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(child: SelectableText(_error ?? '')),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
      ),
    );
  }

  String _providerKey(String provider) {
    switch (provider) {
      case 'local':
        return 'sc_provider_local';
      case 'cloud_gemini':
        return 'sc_provider_cloud_gemini';
      case 'cloud_openai':
        return 'sc_provider_cloud_openai';
      case 'none':
      default:
        return 'sc_provider_none';
    }
  }
}
