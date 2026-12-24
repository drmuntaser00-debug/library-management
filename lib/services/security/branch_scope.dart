import '../../data/data_exception.dart';
import '../../models/branch.dart';
import '../../models/user.dart';

/// نطاق الفروع (Branch Scope):
/// - المدير العام (admin / superAdmin) يرى كل الفروع ويستطيع التبديل بينها.
/// - أي مستخدم آخر مربوط بفرع واحد فقط؛ لا يقرأ ولا يكتب في فرع غيره.
/// - لو كان هناك فرع واحد فقط، يُثبَّت عليه الجميع (المدير العام مديراً للفرع).
class BranchScope {
  BranchScope._();

  static User? _user;
  static List<Branch> _branches = const <Branch>[];

  /// تُستدعى من BranchState عند تسجيل الدخول/الاستعادة/الخروج.
  static void setSession(User? user, List<Branch> branches) {
    _user = user;
    _branches = List<Branch>.unmodifiable(branches);
  }

  static void clear() {
    _user = null;
    _branches = const <Branch>[];
  }

  static bool isGeneralManager(User? user) =>
      user != null && user.role.isGeneralManager;

  /// الفروع التي يحق للمستخدم رؤيتها.
  static List<Branch> allowedBranches(User? user, List<Branch> branches) {
    if (user == null) return branches;
    if (isGeneralManager(user)) return branches;
    final own = user.branchId;
    if (own != null) {
      return branches.where((b) => b.id == own).toList();
    }
    if (branches.length == 1) return branches;
    return const <Branch>[];
  }

  /// الفرع الثابت لمستخدم غير مدير عام، أو null إن كان مديراً عاماً.
  static int? fixedBranchId(User? user, List<Branch> branches) {
    if (user == null || isGeneralManager(user)) return null;
    final allowed = allowedBranches(user, branches);
    if (allowed.length == 1) return allowed.first.id;
    return user.branchId;
  }

  /// للمدير العام: يرجع الفرع المطلوب (أو null = كل الفروع).
  /// لغير المدير العام: يتجاهل المطلوب ويرجع فرعه الثابت، أو -1 إن كان
  /// غير مربوط بفرع مع وجود أكثر من فرع (فتُرجع الاستعلامات فارغة).
  static int? effectiveBranchId(int? requested) {
    final user = _user;
    if (user == null) return requested;
    if (isGeneralManager(user)) return requested;
    final fixed = fixedBranchId(user, _branches);
    if (fixed != null) return fixed;
    if (_branches.length > 1) return -1;
    return null;
  }

  /// يُستخدم قبل أي كتابة: يمنع غير المدير العام من الكتابة في فرع آخر
  /// ويرجع الفرع الفعّال الذي يجب الكتابة فيه.
  static int? resolveWritableBranch(int? requested) {
    final user = _user;
    if (user == null) return requested;
    if (isGeneralManager(user)) return requested;
    final fixed = fixedBranchId(user, _branches);
    if (fixed == null) {
      if (_branches.length > 1) {
        throw const DataException('حسابك غير مربوط بفرع؛ اطلب من المدير العام تعيين فرعك');
      }
      return requested;
    }
    if (requested != null && requested != fixed) {
      throw const DataException('ليس لديك صلاحية للوصول إلى بيانات فرع آخر');
    }
    return fixed;
  }
}
