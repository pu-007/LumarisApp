import 'dart:convert';

import 'package:flutter/widgets.dart' show StringCharacters;

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services/prefs_service.dart';
import '../../core/utils/app_logger.dart';
import '../../state/prefs_keys.dart';
import '../../state/school_store.dart';
import '../../state/user_store.dart';
import '../basic/models/school.dart';
import '../education/apis/link_api.dart';
import '../education/models/link_model.dart';
import 'app_action.dart';

String schoolActionId(String school, String key) =>
    'tool.${base64Url.encode(utf8.encode(jsonEncode([school, key]))).replaceAll('=', '')}';

bool isSeatReservation(Uri? uri) =>
    uri != null &&
    uri.scheme == 'https' &&
    uri.userInfo.isEmpty &&
    uri.host == 'libspace.xauat.edu.cn' &&
    uri.port == 443;

List<AppAction> schoolActions(
  String school,
  Iterable<CategoryModel> categories,
) {
  final actions = <String, AppAction>{};
  for (final link in categories.expand((category) => category.links)) {
    final uri = Uri.tryParse(link.url);
    if (school.isEmpty ||
        link.key.isEmpty ||
        link.name.trim().isEmpty ||
        uri == null ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        !const {'https', 'http'}.contains(uri.scheme)) {
      continue;
    }
    final id = schoolActionId(school, link.key);
    if (id.length > 512) continue;
    final library =
        link.name.contains('图书馆') || link.key.toLowerCase().contains('library');
    final seats =
        link.name.contains('座位') ||
        link.name.contains('选座') ||
        link.key.toLowerCase().contains('seat');
    final emoji = link.icon?.trim();
    final campus = school.toUpperCase() == School.defaultCode;
    final reservation = campus && isSeatReservation(uri);
    final academic =
        campus &&
        const {'swjw.xauat.edu.cn', 'gmis.xauat.edu.cn'}.contains(uri.host);
    actions[id] = AppAction(
      id,
      (_) => link.name,
      reservation
          ? CupertinoIcons.bookmark_fill
          : academic
          ? CupertinoIcons.book_fill
          : library || seats
          ? CupertinoIcons.book
          : CupertinoIcons.link,
      null,
      weight: reservation
          ? 95
          : academic
          ? 75
          : 10,
      initialSize: reservation ? ActionSize.row : null,
      shortTitle: academic ? (text) => text.academicSystem : null,
      emoji: emoji != null && emoji.length <= 32 && emoji.characters.length == 1
          ? emoji
          : null,
      preferBrowser:
          campus &&
          (uri.host == 'xauat.edu.cn' ||
              uri.host.endsWith('.xauat.edu.cn') ||
              uri.host == '10.99.144.34'),
      login: true,
      target: uri,
      access: ActionAccess.schoolTool,
    );
  }
  return actions.values.toList();
}

final schoolLinksProvider = FutureProvider<List<CategoryModel>>((ref) async {
  final school = ref.watch(
    schoolStoreProvider.select((value) => value.school?.code),
  );
  final account = ref.watch(
    userStoreProvider.select(
      (value) => value.isLogin ? value.userData?.studentId ?? '' : null,
    ),
  );
  if (school == null) return [];
  if (account == null) return cachedSchoolLinks(school);
  var active = true;
  ref.onDispose(() => active = false);
  try {
    final links = await LinkApi.getLinks(propagateError: true);
    if (active) {
      await PrefsService.instance.setString(
        PrefsKeys.actionTools(school),
        jsonEncode(links),
      );
    }
    return links;
  } catch (error) {
    AppLogger.warning('校园工具刷新失败: $error');
    return cachedSchoolLinks(school);
  }
});

List<CategoryModel> cachedSchoolLinks(String school) {
  try {
    final data = PrefsService.instance.getString(PrefsKeys.actionTools(school));
    if (data != null) {
      return (jsonDecode(data) as List)
          .map((entry) => CategoryModel.fromJson(entry))
          .toList();
    }
  } catch (error) {
    AppLogger.warning('校园工具缓存无效: $error');
  }
  return [];
}
