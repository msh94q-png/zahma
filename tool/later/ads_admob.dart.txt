import 'dart:async';
import 'dart:io' show Platform;

import 'package:google_mobile_ads/google_mobile_ads.dart';

/// AdMob. The unit ids below are Google's public TEST ids: they show
/// "Test Ad" banners and pay nothing. Swap in the real ids from the AdMob
/// account (and the app ids in AndroidManifest.xml / Info.plist) before release.
class AdIds {
  static String get interstitial =>
      Platform.isAndroid ? 'ca-app-pub-3940256099942544/1033173712' : 'ca-app-pub-3940256099942544/4411468910';
  static String get rewarded =>
      Platform.isAndroid ? 'ca-app-pub-3940256099942544/5224354917' : 'ca-app-pub-3940256099942544/1712485313';
}

class Ads {
  static final i = Ads._();
  Ads._();

  InterstitialAd? _inter;
  RewardedAd? _rew;
  bool _ready = false;

  Future<void> init() async {
    try {
      _consent();
      await MobileAds.instance.initialize();
      _ready = true;
      _loadInter();
      _loadRew();
    } catch (_) {}
  }

  /// Google's consent form (shown only where the law needs it, e.g. Europe).
  void _consent() {
    try {
      ConsentInformation.instance.requestConsentInfoUpdate(ConsentRequestParameters(), () {
        ConsentForm.loadAndShowConsentFormIfRequired((_) {});
      }, (_) {});
    } catch (_) {}
  }

  void _loadInter() {
    if (!_ready) return;
    InterstitialAd.load(
      adUnitId: AdIds.interstitial,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (a) => _inter = a,
        onAdFailedToLoad: (_) => _inter = null,
      ),
    );
  }

  void _loadRew() {
    if (!_ready) return;
    RewardedAd.load(
      adUnitId: AdIds.rewarded,
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (a) => _rew = a,
        onAdFailedToLoad: (_) => _rew = null,
      ),
    );
  }

  /// Shows a between-levels ad if one is loaded. Finishes when it closes.
  Future<void> showInterstitial() async {
    final ad = _inter;
    if (ad == null) {
      _loadInter();
      return;
    }
    _inter = null;
    final done = Completer<void>();
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (a) {
        a.dispose();
        _loadInter();
        if (!done.isCompleted) done.complete();
      },
      onAdFailedToShowFullScreenContent: (a, _) {
        a.dispose();
        _loadInter();
        if (!done.isCompleted) done.complete();
      },
    );
    await ad.show();
    return done.future;
  }

  /// Shows a rewarded ad. Returns null if none was ready,
  /// otherwise whether the player watched it to the end.
  Future<bool?> showRewarded() async {
    final ad = _rew;
    if (ad == null) {
      _loadRew();
      return null;
    }
    _rew = null;
    var earned = false;
    final done = Completer<bool?>();
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (a) {
        a.dispose();
        _loadRew();
        if (!done.isCompleted) done.complete(earned);
      },
      onAdFailedToShowFullScreenContent: (a, _) {
        a.dispose();
        _loadRew();
        if (!done.isCompleted) done.complete(null);
      },
    );
    await ad.show(onUserEarnedReward: (_, _) => earned = true);
    return done.future;
  }
}
