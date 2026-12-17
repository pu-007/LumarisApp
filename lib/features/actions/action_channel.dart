import 'package:flutter/services.dart';

class ActionChannel {
  static const channel = MethodChannel('lumaris/actions');

  static Future<bool> request(String operation, String id, String title) async {
    try {
      return await channel.invokeMethod<bool>(operation, {
            'id': id,
            'title': title,
          }) ??
          false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}
