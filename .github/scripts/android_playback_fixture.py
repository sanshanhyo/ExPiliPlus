"""Create synthetic media and Hive settings for Android playback acceptance."""

import json
from pathlib import Path


TITLE = "Playback acceptance fixture"
PARTS = [("Playback blue", "blue", 2), ("Playback red", "red", 0)]
AVID = 987654321


def create_media(directory, run):
    root = Path(directory) / str(AVID)
    for index, (title, color, _) in enumerate(PARTS, 1):
        entry = root / str(index)
        media = entry / "16" / "0.mp4"
        media.parent.mkdir(parents=True, exist_ok=True)
        run([
            "ffmpeg", "-hide_banner", "-loglevel", "error", "-y",
            "-f", "lavfi", "-i", f"color=c={color}:s=640x360:r=24:d=60",
            "-f", "lavfi", "-i", "color=c=white:s=48x48:r=24:d=60",
            "-filter_complex", "[0:v][1:v]overlay=x='mod(t*100,580)':y=140:shortest=1",
            "-an", "-c:v", "libx264", "-preset", "ultrafast", "-pix_fmt",
            "yuv420p", "-movflags", "+faststart", str(media),
        ], timeout=60)
        size = media.stat().st_size
        data = {
            "media_type": 1, "has_dash_audio": False, "is_completed": True,
            "total_bytes": size, "downloaded_bytes": size,
            "title": TITLE, "type_tag": "16", "cover": "",
            "video_quality": 16, "prefered_video_quality": 16,
            "quality_pithy_description": "360P", "guessed_total_bytes": size,
            "total_time_milli": 60000, "danmaku_count": 0,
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
