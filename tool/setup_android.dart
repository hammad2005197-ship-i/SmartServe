// SMART SERVE — Android project setup.
//
// Run AFTER `flutter create . --org com.smartserve --project-name smart_serve --platforms android`
// (setup.bat does both). It patches the files Flutter generated for YOUR Flutter version:
//   * AndroidManifest.xml  -> permissions, app name, Google Maps key placeholder, cleartext for local dev
//   * app/build.gradle(.kts) -> minSdk 23, core library desugaring, MAPS_API_KEY from local.properties
//   * MainActivity.kt      -> FlutterFragmentActivity (required by fingerprint/face unlock)
//   * launcher icons       -> Smart Serve logo
// Safe to run more than once.
import 'dart:io';

void main() {
  final app = Directory('android/app');
  if (!app.existsSync()) {
    stderr.writeln('android/app not found. Run first:\n  flutter create . --org com.smartserve --project-name smart_serve --platforms android');
    exit(1);
  }
  _manifest();
  _gradle();
  _mainActivity();
  _icons();
  _localProperties();
  stdout.writeln('\n✔ Android project configured for Smart Serve.');
}

void _manifest() {
  final f = File('android/app/src/main/AndroidManifest.xml');
  var s = f.readAsStringSync();
  if (s.contains('SMARTSERVE-PATCHED')) return stdout.writeln('• Manifest already patched');
  const perms = '''
    <!-- SMARTSERVE-PATCHED -->
    <uses-permission android:name="android.permission.INTERNET"/>
    <uses-permission android:name="android.permission.CAMERA"/>
    <uses-permission android:name="android.permission.ACCESS_FINE_LOCATION"/>
    <uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION"/>
    <uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>
    <uses-permission android:name="android.permission.USE_BIOMETRIC"/>
    <uses-permission android:name="android.permission.VIBRATE"/>
    <uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED"/>
''';
  final open = RegExp(r'<manifest[^>]*>').firstMatch(s)!;
  s = s.replaceRange(open.end, open.end, '\n$perms');
  s = s.replaceFirst(RegExp(r'android:label="[^"]*"'), 'android:label="Smart Serve"');
  if (!s.contains('usesCleartextTraffic')) {
    // allows http://10.0.2.2:3000 during local development; Azure uses https
    s = s.replaceFirst('<application', '<application\n        android:usesCleartextTraffic="true"');
  }
  const meta = '''
        <meta-data android:name="com.google.android.geo.API_KEY" android:value="\${MAPS_API_KEY}"/>
        <meta-data android:name="com.google.firebase.messaging.default_notification_channel_id" android:value="smartserve_default"/>
''';
  s = s.replaceFirst('</application>', '$meta    </application>');
  const queries = '''
        <intent>
            <action android:name="android.intent.action.VIEW"/>
            <data android:scheme="https"/>
        </intent>
''';
  if (s.contains('<queries>')) {
    s = s.replaceFirst('<queries>', '<queries>\n$queries');
  } else {
    s = s.replaceFirst('</manifest>', '    <queries>\n$queries    </queries>\n</manifest>');
  }
  f.writeAsStringSync(s);
  stdout.writeln('• AndroidManifest.xml patched');
}

void _gradle() {
  final kts = File('android/app/build.gradle.kts');
  final groovy = File('android/app/build.gradle');
  final isKts = kts.existsSync();
  final f = isKts ? kts : groovy;
  if (!f.existsSync()) {
    stderr.writeln('! app build.gradle not found — skipped');
    return;
  }
  var s = f.readAsStringSync();
  if (s.contains('SMARTSERVE-PATCHED')) return stdout.writeln('• Gradle already patched');

  s = s.replaceAll(RegExp(r'minSdk(Version)?\s*=?\s*flutter\.minSdkVersion'), isKts ? 'minSdk = 23' : 'minSdkVersion 23');
  s = s.replaceAll(RegExp(r'minSdk\s*=\s*(1\d|2[0-2])\b'), 'minSdk = 23');

  if (isKts) {
    s = '''// SMARTSERVE-PATCHED
import java.util.Properties

val smartServeLocalProps = Properties().apply {
    val f = rootProject.file("local.properties")
    if (f.exists()) f.inputStream().use { load(it) }
}
val mapsApiKey: String = smartServeLocalProps.getProperty("MAPS_API_KEY") ?: ""

$s''';
    s = s.replaceFirst(RegExp(r'compileOptions\s*\{'), 'compileOptions {\n        isCoreLibraryDesugaringEnabled = true');
    s = s.replaceFirst(RegExp(r'defaultConfig\s*\{'), 'defaultConfig {\n        manifestPlaceholders["MAPS_API_KEY"] = mapsApiKey\n        multiDexEnabled = true');
    s += '''

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
''';
  } else {
    s = '''// SMARTSERVE-PATCHED
def smartServeLocalProps = new Properties()
def smartServePropsFile = rootProject.file('local.properties')
if (smartServePropsFile.exists()) { smartServePropsFile.withReader('UTF-8') { r -> smartServeLocalProps.load(r) } }
def mapsApiKey = smartServeLocalProps.getProperty('MAPS_API_KEY') ?: ''

$s''';
    s = s.replaceFirst(RegExp(r'compileOptions\s*\{'), 'compileOptions {\n        coreLibraryDesugaringEnabled true');
    s = s.replaceFirst(RegExp(r'defaultConfig\s*\{'), 'defaultConfig {\n        manifestPlaceholders += [MAPS_API_KEY: mapsApiKey]\n        multiDexEnabled true');
    s += '''

dependencies {
    coreLibraryDesugaring 'com.android.tools:desugar_jdk_libs:2.1.4'
}
''';
  }
  f.writeAsStringSync(s);
  stdout.writeln('• ${f.path} patched (minSdk 23, desugaring, Maps key placeholder)');
}

void _mainActivity() {
  final dir = Directory('android/app/src/main');
  final files = dir
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('MainActivity.kt') || f.path.endsWith('MainActivity.java'));
  for (final f in files) {
    var s = f.readAsStringSync();
    if (s.contains('FlutterFragmentActivity')) continue;
    s = s.replaceAll('io.flutter.embedding.android.FlutterActivity', 'io.flutter.embedding.android.FlutterFragmentActivity');
    s = s.replaceAll(RegExp(r'\bFlutterActivity\b'), 'FlutterFragmentActivity');
    f.writeAsStringSync(s);
    stdout.writeln('• ${f.path} -> FlutterFragmentActivity');
  }
}

void _icons() {
  const sizes = ['mdpi', 'hdpi', 'xhdpi', 'xxhdpi', 'xxxhdpi'];
  for (final d in sizes) {
    final src = File('assets/branding/android/mipmap-$d/ic_launcher.png');
    final dst = File('android/app/src/main/res/mipmap-$d/ic_launcher.png');
    if (src.existsSync() && dst.parent.existsSync()) src.copySync(dst.path);
  }
  stdout.writeln('• Launcher icons copied');
}

void _localProperties() {
  final f = File('android/local.properties');
  if (!f.existsSync()) return;
  final s = f.readAsStringSync();
  if (!s.contains('MAPS_API_KEY')) {
    f.writeAsStringSync('$s\n# Google Maps Android API key (optional). Then run with MAPS_ENABLED=true\nMAPS_API_KEY=\n');
    stdout.writeln('• Added MAPS_API_KEY= line to android/local.properties');
  }
}
