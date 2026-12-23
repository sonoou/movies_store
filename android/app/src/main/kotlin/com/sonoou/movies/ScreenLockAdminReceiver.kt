package com.sonoou.movies

import android.app.admin.DeviceAdminReceiver

/**
 * Legacy device administrator receiver kept only so existing installs can remove active admin
 * during startup cleanup. This class, res/xml/device_admin.xml, and the AndroidManifest
 * receiver entry can be deleted in a later release.
 */
class ScreenLockAdminReceiver : DeviceAdminReceiver()
