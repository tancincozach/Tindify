import 'dart:io';

import 'package:flutter/services.dart';

/// Runtime camera permission abstraction. The manifest already declares
/// CAMERA through the existing barcode scanner plugin, so capture requests it
/// before launching the camera and handles denial explicitly.
abstract interface class ReceiptCameraPermission {
  Future<bool> hasPermission();

  Future<bool> requestPermission();

  Future<void> openAppSettings();
}

class PlatformReceiptCameraPermission implements ReceiptCameraPermission {
  const PlatformReceiptCameraPermission();

  static const _channel = MethodChannel('tindify/camera_permission');

  @override
  Future<bool> hasPermission() async {
    if (!Platform.isAndroid) return true;
    try {
      return await _channel.invokeMethod<bool>('hasPermission') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<bool> requestPermission() async {
    if (!Platform.isAndroid) return true;
    try {
      return await _channel.invokeMethod<bool>('requestPermission') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<void> openAppSettings() async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<void>('openAppSettings');
    } on PlatformException {
      // Best effort: settings screen may be unavailable on some devices.
    } on MissingPluginException {
      // No platform handler (e.g. host tests): nothing to open.
    }
  }
}
