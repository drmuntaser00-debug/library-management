import 'package:flutter/foundation.dart';

import '../data/repositories/branch_repository.dart';
import '../data/repositories/settings_repository.dart';
import '../models/branch.dart';
import '../models/user.dart';
import '../services/security/branch_scope.dart';

/// الفرع الحالي وقائمة الفروع. null في [currentBranchId] تعني «كل الفروع» (للمدير العام فقط).
///
/// - المدير العام (admin / superAdmin): يرى كل الفروع ويستطيع التبديل بينها.
/// - غيره: يُثبَّت على فرعه فقط (locked) ولا يرى غيره.
/// - لو كان هناك فرع واحد فقط: يُختار تلقائياً ونُخفي المبدّل.
class BranchState extends ChangeNotifier {
  BranchState(this._branchRepository, this._settingsRepository,
      {User? Function()? userProvider})
      : _userProvider = userProvider;

  final BranchRepository _branchRepository;
  final SettingsRepository _settingsRepository;
  final User? Function()? _userProvider;

  static const String _kCurrentBranch = 'current_branch_id';

  List<Branch> branches = <Branch>[];
  List<Branch> visibleBranches = <Branch>[];
  int? currentBranchId;
  bool isLoading = true;

  /// هل المستخدم الحالي غير مدير عام ومربوط بفرع ثابت؟
  bool locked = false;

  /// الحساب غير مربوط بأي فرع مع وجود أكثر من فرع: لا صلاحية لأي بيانات.
  bool scopeDenied = false;

  User? _user;

  Branch? get currentBranch {
    for (final b in branches) {
      if (b.id == currentBranchId) return b;
    }
    return null;
  }

  bool get isGeneralManager => BranchScope.isGeneralManager(_user);

  /// يظهر مبدّل الفروع فقط لو فيه أكثر من فرع مسموح للمستخدم.
  bool get showBranchMenu => !scopeDenied && visibleBranches.length > 1;

  /// هل يستطيع التبديل؟ المدير العام فقط ومع وجود أكثر من فرع.
  bool get canSwitchBranch => showBranchMenu && !locked;

  Future<void> load() async {
    isLoading = true;
    notifyListeners();
    try {
      branches = await _branchRepository.list();
      _user = _userProvider?.call() ?? _user;
      final saved = await _settingsRepository.getInt(_kCurrentBranch, fallback: 0);
      _applyScope(savedId: saved, persist: false);
    } catch (_) {
      branches = <Branch>[];
      visibleBranches = <Branch>[];
    }
    isLoading = false;
    notifyListeners();
  }

  /// يُستدعى عند تسجيل الدخول/الاستعادة/الخروج (من AuthState).
  void applyUserScope(User? user) {
    _user = user;
    _applyScope(savedId: currentBranchId, persist: true);
    notifyListeners();
  }

  void _applyScope({int? savedId, required bool persist}) {
    if (_user == null) {
      locked = false;
      scopeDenied = false;
      visibleBranches = List<Branch>.from(branches);
      if (savedId != null && savedId > 0 && branches.any((b) => b.id == savedId)) {
        currentBranchId = savedId;
      } else if (branches.isNotEmpty) {
        currentBranchId = branches.first.id;
      } else {
        currentBranchId = null;
      }
      BranchScope.setSession(null, branches);
      return;
    }

    if (BranchScope.isGeneralManager(_user)) {
      locked = false;
      scopeDenied = false;
      visibleBranches = List<Branch>.from(branches);
      if (savedId != null && savedId > 0 && branches.any((b) => b.id == savedId)) {
        currentBranchId = savedId;
      } else if (branches.isNotEmpty) {
        currentBranchId = branches.first.id;
      } else {
        currentBranchId = null;
      }
      BranchScope.setSession(_user, branches);
      return;
    }

    // غير المدير العام: فرع ثابت.
    locked = true;
    final fixed = BranchScope.fixedBranchId(_user, branches);
    if (fixed != null) {
      scopeDenied = false;
      currentBranchId = fixed;
      visibleBranches = branches.where((b) => b.id == fixed).toList();
    } else if (branches.length <= 1) {
      scopeDenied = false;
      currentBranchId = branches.isEmpty ? null : branches.first.id;
      visibleBranches = List<Branch>.from(branches);
    } else {
      scopeDenied = true;
      currentBranchId = null;
      visibleBranches = <Branch>[];
      BranchScope.setSession(_user, branches);
      return;
    }
    BranchScope.setSession(_user, branches);
  }

  Future<void> select(int? branchId) async {
    if (locked || scopeDenied) return; // فرع المستخدم ثابت لا يُغيَّر
    if (branchId != null && !branches.any((b) => b.id == branchId)) return;
    currentBranchId = branchId;
    await _settingsRepository.setValue(_kCurrentBranch, '${branchId ?? 0}');
    notifyListeners();
  }
}
