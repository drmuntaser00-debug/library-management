import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/repositories/clinic_repository.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/clinic_strings.dart';
import '../../models/clinic.dart';
import '../../services/security/permissions.dart';
import '../../state/auth_state.dart';
import '../../theme/app_spacing.dart';
import '../../utils/formatters.dart';
import '../../widgets/app_page.dart';
import '../../widgets/surface_card.dart';
import 'clinic_screen.dart';
import 'clinic_visit_screens.dart';

/// ملفات المرضى: كل الزيارات السابقة بالتشخيص والروشتة ونتائج الفحوصات.
/// لصاحب صلاحية الملف الطبي بس.
class PatientFilesScreen extends StatefulWidget {
  const PatientFilesScreen({super.key});

  @override
  State<PatientFilesScreen> createState() => _PatientFilesScreenState();
}

class _PatientFilesScreenState extends State<PatientFilesScreen> {
  List<ClinicVisit> _patients = const <ClinicVisit>[];
  ClinicVisit? _selected;
  List<PatientVisitHistory> _history = const <PatientVisitHistory>[];

  Future<void> _search(String term) async {
    final found = await clinicRepoOf(context).searchPatients(term);
    if (mounted) setState(() => _patients = found);
  }

  Future<void> _open(ClinicVisit v) async {
    final history = await clinicRepoOf(context).patientHistory(subscriberId: v.subscriberId, phone: v.patientPhone, name: v.patientName);
    if (mounted) {
      setState(() {
        _selected = v;
        _history = history;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final user = context.watch<AuthState>().currentUser;
    if (!can(user, AppPermission.viewMedical)) {
      return AppPage(title: context.s.t('nav_patient_files'), body: Center(child: Text(clt('cl_no_access'))));
    }
    final selected = _selected;
    return AppPage(
      title: context.s.t('nav_patient_files'),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: <Widget>[
          TextField(
            decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: clt('cl_search_patient')),
            onChanged: _search,
          ),
          const SizedBox(height: AppSpacing.sm),
          if (selected == null) ...<Widget>[
            if (_patients.isEmpty) Padding(padding: const EdgeInsets.all(AppSpacing.xl), child: Center(child: Text(clt('cl_pick_patient')))),
            for (final p in _patients)
              ListTile(
                leading: const Icon(Icons.person_outline),
                title: Text(p.patientName),
                subtitle: Text(<String>[if ((p.patientPhone ?? '').isNotEmpty) p.patientPhone!, Formatters.date(p.arrivedAt)].join(' · ')),
                onTap: () => _open(p),
              ),
          ] else ...<Widget>[
            Row(
              children: <Widget>[
                Expanded(child: Text(selected.patientName, style: theme.textTheme.titleLarge)),
                TextButton(onPressed: () => setState(() => _selected = null), child: Text(MaterialLocalizations.of(context).backButtonTooltip)),
              ],
            ),
            if (_history.isEmpty) Text(clt('cl_no_history')),
            for (final h in _history)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: SurfaceCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              <String>[
                                clt('cl_visit_on', <String, Object>{'date': Formatters.dateTime(h.visit.arrivedAt)}),
                                if ((h.record?.doctorName ?? h.visit.doctorName ?? '').isNotEmpty) (h.record?.doctorName ?? h.visit.doctorName)!,
                              ].join(' · '),
                              style: theme.textTheme.titleSmall,
                            ),
                          ),
                          if (h.prescription.isNotEmpty)
                            IconButton(
                              tooltip: clt('cl_print_prescription'),
                              icon: const Icon(Icons.print_outlined),
                              onPressed: () => printPrescription(context, clinicRepoOf(context), h.visit.id!, station: 'doctor'),
                            ),
                        ],
                      ),
                      if ((h.record?.complaint ?? '').isNotEmpty) Text('${clt('cl_complaint')}: ${h.record!.complaint}'),
                      if ((h.record?.vitals ?? '').isNotEmpty) Text('${clt('cl_vitals')}: ${h.record!.vitals}'),
                      if ((h.record?.diagnosis ?? '').isNotEmpty) Text('${clt('cl_diagnosis')}: ${h.record!.diagnosis}', style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                      if ((h.record?.notes ?? '').isNotEmpty) Text('${clt('cl_notes')}: ${h.record!.notes}'),
                      if (h.prescription.isNotEmpty) ...<Widget>[
                        const SizedBox(height: AppSpacing.xs),
                        Text(clt('cl_prescription'), style: theme.textTheme.labelLarge),
                        for (final p in h.prescription) Text('• ${p.drugName}${p.directions.isEmpty ? '' : ' (${p.directions})'}'),
                      ],
                      if (h.tests.isNotEmpty) ...<Widget>[
                        const SizedBox(height: AppSpacing.xs),
                        Text(clt('cl_lab_results'), style: theme.textTheme.labelLarge),
                        for (final t in h.tests) Text('• ${t.testName}: ${t.result ?? '-'}'),
                      ],
                    ],
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
