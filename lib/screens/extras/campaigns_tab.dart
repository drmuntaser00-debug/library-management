import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/database/app_database.dart';
import '../../data/repositories/customer_group_repository.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/extras_v5_strings.dart';
import '../../models/customer_group.dart';
import '../../services/contact/contact_links.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/app_text_field.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/loading_state.dart';
import '../../widgets/section_header.dart';
import '../../widgets/status_badge.dart';

/// تبويب الحملات: نص رسالة + اختيار المجموعة + قائمة المستلمين وإرسال واتساب.
class CampaignsTab extends StatefulWidget {
  const CampaignsTab({super.key});

  @override
  State<CampaignsTab> createState() => _CampaignsTabState();
}

class _CampaignsTabState extends State<CampaignsTab> {
  late final CustomerGroupRepository _repo;
  List<CampaignMessage> _campaigns = <CampaignMessage>[];
  List<CustomerGroup> _groups = <CustomerGroup>[];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _repo = CustomerGroupRepository(context.read<AppDatabase>());
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _loading = true);
    try {
      final campaigns = await _repo.listCampaigns();
      final groups = await _repo.listGroups();
      if (!mounted) return;
      setState(() {
        _campaigns = campaigns;
        _groups = groups;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _groupName(Strings strings, int? groupId) {
    if (groupId == null) return v5Text(strings, 'x5_all_customers');
    for (final group in _groups) {
      if (group.id == groupId) return group.name;
    }
    return v5Text(strings, 'x5_all_customers');
  }

  Future<void> _openEditor([CampaignMessage? campaign]) async {
    final strings = context.s;
    final nameController = TextEditingController(text: campaign?.name ?? '');
    final messageController = TextEditingController(text: campaign?.message ?? '');
    int? groupId = campaign?.groupId;
    final action = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(v5Text(strings, campaign == null ? 'x5_add_campaign' : 'x5_edit_campaign')),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  AppTextField(
                    controller: nameController,
                    label: v5Text(strings, 'x5_campaign_name'),
                    icon: Icons.campaign_outlined,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  DropdownButtonFormField<int?>(
                    value: groupId,
                    isExpanded: true,
                    decoration: InputDecoration(labelText: v5Text(strings, 'x5_group')),
                    items: <DropdownMenuItem<int?>>[
                      DropdownMenuItem<int?>(
                        value: null,
                        child: Text(v5Text(strings, 'x5_all_customers')),
                      ),
                      for (final group in _groups)
                        DropdownMenuItem<int?>(value: group.id, child: Text(group.name)),
                    ],
                    onChanged: (value) => setDialogState(() => groupId = value),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AppTextField(
                    controller: messageController,
                    label: v5Text(strings, 'x5_message'),
                    icon: Icons.chat_outlined,
                    maxLines: 3,
                  ),
                ],
              ),
            ),
          ),
          actions: <Widget>[
            if (campaign?.id != null)
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, 'delete'),
                child: Text(strings.t('delete')),
              ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, 'cancel'),
              child: Text(strings.t('cancel')),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(dialogContext, 'save'),
              child: Text(strings.t('save')),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (action == 'delete' && campaign?.id != null) {
      final confirmed = await showConfirmDialog(
        context,
        title: strings.t('delete'),
        message: v5Text(strings, 'x5_delete_confirm'),
        confirmLabel: strings.t('delete'),
        cancelLabel: strings.t('cancel'),
        danger: true,
      );
      if (!confirmed) return;
      await _repo.deleteCampaign(campaign!.id!);
      await _load();
      return;
    }
    if (action != 'save') return;
    try {
      final entry = CampaignMessage(
        id: campaign?.id,
        name: nameController.text.trim(),
        groupId: groupId,
        message: messageController.text.trim(),
        channel: campaign?.channel ?? 'whatsapp',
        status: campaign?.status ?? 'draft',
        createdAt: campaign?.createdAt ?? DateTime.now(),
        updatedAt: DateTime.now(),
      );
      await _repo.saveCampaign(entry);
      await _load();
    } catch (error) {
      if (mounted) showAppSnackBar(context, '$error', type: AppSnackType.error);
    }
  }

  Future<void> _openRecipients(CampaignMessage campaign) async {
    final strings = context.s;
    final recipients = await _repo.recipientsFor(groupId: campaign.groupId);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('${v5Text(strings, 'x5_recipients')} (${recipients.length})'),
        content: SizedBox(
          width: 420,
          height: 320,
          child: recipients.isEmpty
              ? Text(v5Text(strings, 'x5_no_groups'))
              : ListView(
                  children: <Widget>[
                    for (final person in recipients)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(person.name),
                        subtitle: Text(person.phone ?? v5Text(strings, 'x5_no_phone')),
                        trailing: person.phone == null
                            ? null
                            : IconButton(
                                icon: const Icon(Icons.send_outlined),
                                tooltip: v5Text(strings, 'x5_channel_whatsapp'),
                                onPressed: () async {
                                  final uri = whatsappUri(person.phone);
                                  if (uri == null) return;
                                  final full = '$uri?text=${Uri.encodeComponent(campaign.message)}';
                                  try {
                                    await launchUrl(Uri.parse(full), mode: LaunchMode.externalApplication);
                                  } catch (_) {}
                                },
                              ),
                      ),
                  ],
                ),
        ),
        actions: <Widget>[
          if (campaign.id != null && campaign.status != 'sent')
            TextButton(
              onPressed: () async {
                await _repo.markCampaignSent(campaign.id!);
                if (dialogContext.mounted) Navigator.pop(dialogContext);
                await _load();
              },
              child: Text(v5Text(strings, 'x5_mark_sent')),
            ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(strings.t('close')),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    if (_loading) return const LoadingState();
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: <Widget>[
        SectionHeader(
          title: v5Text(strings, 'x5_campaigns_tab'),
          icon: Icons.campaign_outlined,
          actionLabel: v5Text(strings, 'x5_add_campaign'),
          onAction: () => _openEditor(),
        ),
        const SizedBox(height: AppSpacing.sm),
        if (_campaigns.isEmpty)
          EmptyState(
            icon: Icons.campaign_outlined,
            title: v5Text(strings, 'x5_no_campaigns'),
            actionLabel: v5Text(strings, 'x5_add_campaign'),
            onAction: () => _openEditor(),
          )
        else
          for (final campaign in _campaigns)
            AppCard(
              margin: const EdgeInsets.only(bottom: AppSpacing.sm),
              onTap: () => _openRecipients(campaign),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(campaign.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                        const SizedBox(height: 2),
                        Text(
                          '${_groupName(strings, campaign.groupId)} • ${campaign.message}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  StatusBadge(
                    label: v5Text(strings, campaign.status == 'sent' ? 'x5_sent' : 'x5_draft'),
                    color: campaign.status == 'sent' ? colors.success : colors.muted,
                  ),
                ],
              ),
            ),
      ],
    );
  }
}

/// اسم مختصر لأنواع النصوص لتقليل تكرار الاستيراد في الدوال المساعدة.
typedef Strings = AppStrings;
