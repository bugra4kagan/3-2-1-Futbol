// A platform-specific copy must never pick up a previous web/Android build.
const ios = process.argv.includes('ios') || process.env.CAPACITOR_PLATFORM === 'ios';
const config = {
  appId: 'com.futbol321.challenge',
  appName: '3-2-1 Futbol : Kafa Kafaya',
  webDir: ios ? 'build/ios-web' : 'dist',
  bundledWebRuntime: false,
  ios: {
    // Exclude AdMob & Android-only plugins from the iOS native bundle (ads/IAP disabled)
    includePlugins: ['@capacitor/app'],
    contentInset: 'never',
    backgroundColor: '#0D3822',
    preferredContentMode: 'mobile',
    allowsLinkPreview: false,
  },
  plugins: ios ? {} : {
    AdMob: {
      appIdAndroid: 'ca-app-pub-3940256099942544~3347511713',
    },
  },
};

export default config;
