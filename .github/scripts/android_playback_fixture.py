"""Create synthetic media and Hive settings for Android playback acceptance."""

import hashlib
import json
from pathlib import Path
import shutil


TITLE = "Playback acceptance fixture"
PARTS = [("Playback blue", "blue", 2), ("Playback red", "red", 0)]
AVID = 987654321
MEDIA_DURATION_MS = 300000
MEDIA_SHA256 = {
    "blue": "9af558c690a7a1c8ca4736558d26329a94cf3d5d97016f6da35b73b340d0cc70",
    "red": "acf0c34afa4a343621d6d6bec27cd18a757162b068869aeeb9932c496d5dc9f6",
}


def create_media(directory):
    root = Path(directory) / str(AVID)
    fixtures = Path(__file__).resolve().parents[1] / "fixtures" / "android-playback"
    for index, (title, color, _) in enumerate(PARTS, 1):
        entry = root / str(index)
        media = entry / "16" / "0.mp4"
        media.parent.mkdir(parents=True, exist_ok=True)
        source = fixtures / f"{color}.mp4"
        if hashlib.sha256(source.read_bytes()).hexdigest() != MEDIA_SHA256[color]:
            raise RuntimeError(f"Synthetic playback fixture checksum mismatch: {source.name}")
        shutil.copyfile(source, media)
        size = media.stat().st_size
        data = {
            "media_type": 1, "has_dash_audio": False, "is_completed": True,
            "total_bytes": size, "downloaded_bytes": size,
            "title": TITLE, "type_tag": "16", "cover": "",
            "video_quality": 16, "prefered_video_quality": 16,
            "quality_pithy_description": "360P", "guessed_total_bytes": size,
            "total_time_milli": MEDIA_DURATION_MS, "danmaku_count": 0,
            "time_update_stamp": 1, "time_create_stamp": 1,
            "can_play_in_advance": False, "interrupt_transform_temp_file": False,
            "avid": AVID, "bvid": "BV17x411w7KC",
            "page_data": {
                "cid": AVID + index, "page": index, "part": title,
                "has_alias": False, "tid": 0, "width": 640,
                "height": 360, "rotate": 0,
            },
        }
        (entry / "entry.json").write_text(json.dumps(data))
    return root


def configure_settings(directory, packages, run):
    # Use the project's Hive implementation without importing Flutter libraries.
    script = Path(directory) / "configure_playback.dart"
    script.write_text("""
import 'package:hive_ce/hive.dart';
Future<void> main(List<String> args) async {
  Hive.init(args.single);
  final setting = await Hive.openBox<dynamic>('setting');
  await setting.putAll({
    'appLanguage': 'en',
    'enableHA': false,
    'hardwareDecoding': 'no',
    'autoPlayEnable': true,
    'horizontalScreen': false,
    'enableAutoEnter': false,
    'autoPiP': false,
    'enableBackgroundPlay': false,
    'continuePlayInBackground': false,
    'replyUsernameFilterList': '',
    'replyUidLengthLimit': 0,
  });
  final localCache = await Hive.openBox<dynamic>('localcache');
  await localCache.put('onboardingVersion', 1);
  await Hive.close();
}
""")
    run(["dart", f"--packages={Path(packages).resolve()}", str(script), str(directory)], timeout=60)
