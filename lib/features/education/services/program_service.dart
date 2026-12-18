import '../../../core/services/network_exception.dart';
import '../apis/program_api.dart';
import '../models/edu_api_codes.dart';
import '../models/plan_course.dart';
import 'auth_service.dart';
import 'education_write_guard.dart';

class ProgramService {
  static Future<List<PlanCourse>> getProgram({
    bool forceRefresh = false,
  }) async {
    final user = await AuthService.getUserData();
    if (user == null || user.studentId.isEmpty) {
      throw AuthenticationException('请先登录教务系统');
    }
    return ProgramApi.getProgram(user.studentId, forceRefresh: forceRefresh);
  }

  static Future<List<PlanCourseList>> getPrograms({
    bool forceRefresh = false,
  }) async {
    final user = await AuthService.getUserData();
    if (user == null || user.studentId.isEmpty) {
      throw AuthenticationException('请先登录教务系统');
    }
    final session = EducationWriteGuard.capture();
    final groups = <String, List<PlanCourse>>{};
    try {
      final result = await ProgramApi.getProgramDic(
        user.studentId,
        forceRefresh: forceRefresh,
      );
      for (final entry in result.entries) {
        if (entry.value.isNotEmpty) groups[entry.key] = entry.value;
      }
    } on NetworkException catch (error) {
      if (error.statusCode != 404 && error.apiCode != EduApiCodes.notFound) {
        rethrow;
      }
    }
    if (!EducationWriteGuard.isCurrent(session)) {
      throw AuthenticationException('登录状态已变更');
    }
    if (groups.isEmpty) {
      final courses = await ProgramApi.getProgram(
        user.studentId,
        forceRefresh: forceRefresh,
      );
      if (!EducationWriteGuard.isCurrent(session)) {
        throw AuthenticationException('登录状态已变更');
      }
      for (final course in courses) {
        (groups[course.termStr.trim()] ??= []).add(course);
      }
    }
    return [
      for (final group in groups.entries)
        PlanCourseList(term: group.key, courses: group.value),
    ];
  }
}
