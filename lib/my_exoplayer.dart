
import 'my_exoplayer_platform_interface.dart';

class MyExoplayer {
  Future<String?> getPlatformVersion() {
    return MyExoplayerPlatform.instance.getPlatformVersion();
  }
}
