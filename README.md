<p align="center">
  <img src="https://raw.githubusercontent.com/sanshanhyo/ExPiliPlus/main/assets/images/logo/logo.png" width="160" alt="ExPiliPlus Logo">
</p>

<h1 align="center">ExPiliPlus</h1>

<p align="center">
  使用 Flutter 开发的哔哩哔哩第三方客户端
  <br>
  基于 <a href="https://github.com/bggRGjQaUbCoE/PiliPlus">PiliPlus</a> 二次开发，探索更多个性化与实验性功能
</p>

<p align="center">
  <a href="https://github.com/sanshanhyo/ExPiliPlus/releases/latest"><img src="https://img.shields.io/github/v/release/sanshanhyo/ExPiliPlus?style=flat&logo=github&label=Release" alt="GitHub Release"></a>
  <a href="https://space.bilibili.com/433833099"><img src="https://img.shields.io/badge/Bilibili-散山肆水HyO-00A1D6?style=flat&logo=bilibili&logoColor=white" alt="Bilibili"></a>
  <a href="https://t.me/SanshanHyo"><img src="https://img.shields.io/badge/Telegram-@SanshanHyo-26A5E4?style=flat&logo=telegram&logoColor=white" alt="Telegram"></a>
  <a href="https://github.com/sanshanhyo/ExPiliPlus/blob/main/LICENSE"><img src="https://img.shields.io/github/license/sanshanhyo/ExPiliPlus?style=flat&logo=gnu&label=License" alt="GNU GPL v3"></a>
</p>

<p align="center">
  <img src="https://raw.githubusercontent.com/sanshanhyo/ExPiliPlus/main/assets/screenshots/shots_01.png" width="30%" alt="ExPiliPlus 界面截图 1">
  <img src="https://raw.githubusercontent.com/sanshanhyo/ExPiliPlus/main/assets/screenshots/shots_02.png" width="30%" alt="ExPiliPlus 界面截图 2">
  <img src="https://raw.githubusercontent.com/sanshanhyo/ExPiliPlus/main/assets/screenshots/shots_03.png" width="30%" alt="ExPiliPlus 界面截图 3">
</p>

## 下载

请前往 [Releases](https://github.com/sanshanhyo/ExPiliPlus/releases/latest) 下载最新版本：

## 功能

- [x] 继承 [PiliPlus](https://github.com/bggRGjQaUbCoE/PiliPlus#feat) 的主要功能
- [x] GIF 录制
- [x] 随机播放
- [x] 自动点赞
- [x] 多语言界面（简体中文、繁體中文、English）
- [x] 观看记录的数据统计
- [x] 更多的视频推荐选项和评论过滤
- [x] AI 评论过滤
- [x] 社区空降标注与本地广告识别

空降助手默认使用 `https://bsb.mugendaimewtype.com` 社区镜像的标注数据。未收录赞助段或镜像请求失败时，客户端使用 BiliSmartSkip v2.2.0 的完整算法和口播模型，根据视频章节、简介、字幕和弹幕在本地识别。社区标注支持原有投稿和投票，本地识别结果保存在设备端，低可信片段需要手动确认。相关来源与许可见 [社区项目](https://github.com/BilibiliSponsorBlock/plugin) 和 [BiliSmartSkip 归属说明](third_party/bili_smart_skip/NOTICE.md)。

## To-Do

- [ ] 更好的视频超分
- [ ] 更好的观看设置
- [ ] 更多新功能

欢迎前往 [Issues](https://github.com/sanshanhyo/ExPiliPlus/issues) 提交问题、建议，或分享你“脑洞大开”的新功能构想。

## 与 PiliPlus 的关系

[PiliPlus](https://github.com/bggRGjQaUbCoE/PiliPlus) 由 [bggRGjQaUbCoE](https://github.com/bggRGjQaUbCoE) 维护，并建立在 [guozhigq/Pilipala](https://github.com/guozhigq/pilipala) 与 [orz12/PiliPalaX](https://github.com/orz12/PiliPalaX) 等开源项目的工作之上。在此向这些项目及所有参与开发、维护和贡献的前辈们表示诚挚感谢。

PiliPlus 已经**能够**满足大多数用户的日常使用需求。ExPiliPlus 是一个独立维护的非官方衍生项目，在 PiliPlus 的基础上加入更具个性化、实验性，且未必适合所有用户的功能。如果你希望获得更接近上游设计、维护节奏和使用体验的版本，我们建议**优先选择** [PiliPlus](https://github.com/bggRGjQaUbCoE/PiliPlus)。

ExPiliPlus 的初衷是探索出于个人兴趣提出的功能与交互方式。项目计划持续跟进 PiliPlus 的上游变化，并在此基础上开发和维护自己的扩展功能；适合回馈上游的改进，也会尽可能提交给 PiliPlus。

## 致谢

ExPiliPlus 的实现离不开以下优秀的开源项目与社区资源：

- [bilibili-API-collect](https://github.com/SocialSisterYi/bilibili-API-collect)
- [flutter_meedu_videoplayer](https://github.com/abdelaziz-mahdy/flutter_meedu_videoplayer)
- [media_kit](https://github.com/media-kit/media-kit)
- [Dio](https://pub.dev/packages/dio)
- [Pilipala](https://github.com/guozhigq/pilipala)
- [PiliPalaX](https://github.com/orz12/PiliPalaX)
- [PiliPlus](https://github.com/bggRGjQaUbCoE/PiliPlus)
- [OjinjinNet](https://github.com/LiJiaHua1024/OjinjinNet)

也感谢所有直接或间接参与上述项目的开发者与贡献者。

## 免责声明

ExPiliPlus 是由个人出于学习、研究和兴趣目的维护的开源项目，与哔哩哔哩（bilibili）、上海幻电信息科技有限公司、上海宽娱数码科技有限公司、PiliPlus 及其维护者不存在隶属、授权、认可或其他官方关联。“哔哩哔哩”“bilibili”及相关名称、标识和内容的权利归其各自权利人所有。

使用者应在下载、安装、编译、修改或使用本项目之前，自行了解并遵守所在地法律法规、哔哩哔哩的用户协议与相关平台规则，并自行承担由使用本项目产生的全部风险和责任。严禁将本项目用于侵犯著作权、破坏网络安全、干扰平台正常运营或其他违法违规活动。因使用、无法使用或不当使用本项目所产生的任何直接或间接损失，项目维护者及贡献者在适用法律允许的最大范围内不承担责任。

本项目基于 [GNU General Public License v3.0](https://github.com/sanshanhyo/ExPiliPlus/blob/main/LICENSE) 开源。
