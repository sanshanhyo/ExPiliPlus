# BiliSmartSkip

The local smart-skip detection engine includes a Dart port of BiliSmartSkip by wzy403 and its trained pitch model.

The upstream release is v2.2.0, commit `fc3411c7d990dc9da26ccd552b60a6b1023f1ae5`.

- [Upstream repository](https://github.com/wzy403/BiliSmartSkip)
- [Pinned source](https://github.com/wzy403/BiliSmartSkip/tree/fc3411c7d990dc9da26ccd552b60a6b1023f1ae5)
- [Upstream license](LICENSE)

The Dart implementation under `lib/services/smart_skip/` ports the detection logic from `scr/ad-signals.js`, `scr/segment-detector.js`, `scr/detectors.js`, and `scr/content.js`. The weights in `scr/pitch-model.js` are included in the Dart pitch model. The upstream license text is preserved verbatim in this directory.

ExPiliPlus supplies the Bilibili inputs, stores local results, and presents them through its Flutter player. Detection decisions and evidence are preserved during the port. Changes made for Dart include typed wrappers, time conversion at the player boundary, and native input/output handling.
