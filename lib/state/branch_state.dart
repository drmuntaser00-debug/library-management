import 'package:flutter/foundation.dart';

import '../data/repositories/branch_repository.dart';
import '../data/repositories/settings_repository.dart';
import '../models/branch.dart';

/// الفرع الحالي وقائمة الفروع. null في [currentBranchId] تعني «كل الفروع».
class BranchState extends ChangeNotifier {
  BranchState(this._branchRepository, this._settingsRepository);

  final BranchRepository _branchRepository;
  final SettingsRepository _settingsRepository;

  static const String _kCurrentBranch = 'current_branch_id';

  List<Branch> branches = <Branch>[];
  int? currentBranchId;
  bool isLoading = true;

  Branch? get currentBranch {
    for (final b in branches) {
      if (b.id == currentBranchId) return b;
    }
    return null;
  }

  Future<void> load() async {
    isLoading = true;
    notifyListeners();
    try {
      branches = await _branchRepository.list();
      final saved = await _settingsRepository.getInt(_kCurrentBranch, fallback: 0);
      if (saved > 0 && branches.any((b) => b.id == saved)) {
        currentBranchId = saved;
      } else if (branches.isNotEmpty) {
        currentBranchId = branches.first.id;
      } else {
        currentBranchId = null;
      }
    } catch (_) {
      branches = <Branch>[];
    }
    isLoading = false;
    notifyListeners();
  }

  Future<void> select(int? branchId) async {
    currentBranchId = branchId;
    await _settingsRepository.setValue(_kCurrentBranch, '${branchId ?? 0}');
    notifyListeners();
  }
}
