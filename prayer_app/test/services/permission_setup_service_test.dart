import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:prayer_app/services/device_settings_service.dart';
import 'package:prayer_app/services/permission_setup_service.dart';

class PermissionPhone extends GeolocatorPlatform {
  int requests = 0;
  // Android may report denied on a later check even after permanent denial.
  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.denied;
  @override
  Future<LocationPermission> requestPermission() async {
    requests++;
    return LocationPermission.deniedForever;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'permanently denied location offers settings on the next Enable',
    () async {
      const channel = MethodChannel('prayer_app/device_settings');
      final opened = <String>[];
      final original = GeolocatorPlatform.instance;
      final phone = PermissionPhone();
      GeolocatorPlatform.instance = phone;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            opened.add((call.arguments as Map)['setting'] as String);
            return null;
          });
      addTearDown(() {
        GeolocatorPlatform.instance = original;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });
      final service = AndroidPermissionSetupService();
      await service.request(DeviceSetting.locationPermission);
      expect(phone.requests, 1);
      expect(opened, isEmpty);
      await service.request(DeviceSetting.locationPermission);
      expect(opened, ['appPermissions']);
      expect(phone.requests, 1);
    },
  );
}
