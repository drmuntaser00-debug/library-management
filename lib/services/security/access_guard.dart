import '../../data/data_exception.dart';
import '../../models/user.dart';
import 'permissions.dart';

/// يمنع تنفيذ الإجراء إذا كان المستخدم الحالي لا يملك الصلاحية المطلوبة.
void requirePermission(User? user, AppPermission permission) {
  if (!can(user, permission)) {
    throw const DataException('غير مسموح لك بهذا الإجراء');
  }
}
