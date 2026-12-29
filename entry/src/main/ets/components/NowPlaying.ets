import { Song } from '../model/Song';
import { LyricLine } from '../net/MusicSource';
import { FormatUtil } from '../common/FormatUtil';

/**
 * 播放详情页(页2) —— 手机全屏页 / 平板宽屏右侧栏共用。
 * 封面 + 歌名/歌手 + 歌词(自动滚动高亮) + 进度(可拖) + 上一首/播放暂停/下一首 + 收藏 + 音量。
 * 顶部：‹ 返回搜索页(页1)，标题居中，♡ 收藏，› 进入播放列表(页3)。
 * compact=true 用于宽屏右栏（顶部返回按钮替换为占位、封面偏小）。
 */
@Component
export struct NowPlaying {
  @Prop song: Song = new Song();
  @Prop isPlaying: boolean = false;
  @Prop positionMs: number = 0;
  @Prop durationMs: number = 0;
  @Prop volume: number = 0.8;
  @Prop lyrics: LyricLine[] = [];
  @Prop @Watch('onLyricIndexChange') currentLyricIndex: number = -1;
  @Prop compact: boolean = false;
  @Prop isFavorite: boolean = false;
  onPrev: () => void = () => {
  };
  onNext: () => void = () => {
  };
  onToggle: () => void = () => {
  };
  onSeek: (ms: number) => void = () => {
  };
  onVolume: (v: number) => void = () => {
  };
  onBack: () => void = () => {
  };
  /** 进入播放列表(页3) */
  onQueue: () => void = () => {
  };
  /** 收藏/取消收藏当前歌曲 */
  onFavorite: () => void = () => {
  };
  /** 下载当前歌曲 */
  onDownload: () => void = () => {
  };

  private lyricScroller: Scroller = new Scroller();

  private coverSize(): number {
    return this.compact ? 150 : 240;
  }

  /** 当前歌词行变化时自动滚动到居中 */
  onLyricIndexChange(): void {
    if (this.currentLyricIndex < 0 || this.lyrics.length === 0) {
      return;
    }
    try {
      this.lyricScroller.scrollToIndex(this.currentLyricIndex, true, ScrollAlign.CENTER);
    } catch (e) {
      // 列表尚未渲染完成时忽略
    }
  }

  build() {
    Column() {
      // 顶部栏：‹ 返回 / 标题 / ♡ 收藏 / › 播放列表
      Row() {
        if (this.compact) {
          Text('')
            .width(40)
        } else {
          Text('‹')
            .fontSize(28)
            .fontColor('#333333')
            .width(40)
            .onClick(() => {
              this.onBack();
            })
        }
        Text('正在播放')
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor('#333333')
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
        Text(this.isFavorite ? '♥' : '♡')
          .fontSize(22)
          .fontColor(this.isFavorite ? '#E2584D' : '#333333')
          .width(40)
          .textAlign(TextAlign.Center)
          .onClick(() => {
            this.onFavorite();
          })
        Text('⬇')
          .fontSize(22)
          .fontColor('#333333')
          .width(40)
          .textAlign(TextAlign.Center)
          .onClick(() => {
            this.onDownload();
          })
        Text('›')
          .fontSize(26)
          .fontColor('#333333')
          .width(40)
          .textAlign(TextAlign.End)
          .onClick(() => {
            this.onQueue();
          })
      }
      .width('100%')
      .padding({ left: 12, right: 12, top: 10, bottom: 6 })

      // 封面 + 歌名/歌手
      Column() {
        if (this.song.coverUrl !== '') {
          Image(this.song.coverUrl)
            .width(this.coverSize())
            .height(this.coverSize())
            .borderRadius(this.coverSize() / 2)
            .objectFit(ImageFit.Cover)
            .backgroundColor('#E8E8E8')
        } else {
          Row() {
            Text('🎵')
              .fontSize(this.coverSize() / 3)
              .fontColor('#666666')
          }
          .width(this.coverSize())
          .height(this.coverSize())
          .borderRadius(this.coverSize() / 2)
          .backgroundColor('#E8E8E8')
          .justifyContent(FlexAlign.Center)
        }
        Text(this.song.name === '' ? '未在播放' : this.song.name)
          .fontSize(this.compact ? 16 : 20)
          .fontWeight(FontWeight.Bold)
          .fontColor('#222222')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .margin({ top: 14 })
        Text(this.song.artist)
          .fontSize(13)
          .fontColor('#888888')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .margin({ top: 4 })
      }
      .width('100%')
      .padding({ top: this.compact ? 8 : 20 })

      // 歌词区
      Column() {
        if (this.lyrics.length === 0) {
          Text('暂无歌词')
            .fontSize(14)
            .fontColor('#999999')
        } else {
          List({ scroller: this.lyricScroller }) {
            ForEach(this.lyrics, (ln: LyricLine, idx: number) => {
              ListItem() {
                Text(ln.text)
                  .width('100%')
                  .textAlign(TextAlign.Center)
                  .fontSize(idx === this.currentLyricIndex ? 17 : 14)
                  .fontColor(idx === this.currentLyricIndex ? '#4A90E2' : '#888888')
                  .fontWeight(idx === this.currentLyricIndex ? FontWeight.Bold : FontWeight.Normal)
                  .padding({ top: 6, bottom: 6 })
              }
            }, (ln: LyricLine, idx: number) => idx.toString())
          }
          .width('100%')
          .layoutWeight(1)
        }
      }
      .width('100%')
      .layoutWeight(1)
      .padding({ left: 16, right: 16, top: 8 })
      .justifyContent(FlexAlign.Center)

      // 进度
      Row() {
        Text(FormatUtil.formatDuration(Math.floor(this.positionMs / 1000)))
          .fontSize(10)
          .fontColor('#999999')
        Slider({ value: this.positionMs, min: 0, max: this.durationMs > 0 ? this.durationMs : 1, step: 1000 })
          .layoutWeight(1)
          .margin({ left: 6, right: 6 })
          .onChange((value: number) => {
            this.onSeek(value);
          })
        Text(FormatUtil.formatDuration(Math.floor(this.durationMs / 1000)))
          .fontSize(10)
          .fontColor('#999999')
      }
      .width('100%')
      .padding({ left: 20, right: 20 })
      .margin({ top: 8 })

      // 控制
      Row() {
        Text('⏮')
          .fontSize(30)
          .onClick(() => {
            this.onPrev();
          })
        Text(this.isPlaying ? '⏸' : '▶')
          .fontSize(34)
          .margin({ left: 36, right: 36 })
          .onClick(() => {
            this.onToggle();
          })
        Text('⏭')
          .fontSize(30)
          .onClick(() => {
            this.onNext();
          })
      }
      .width('100%')
      .justifyContent(FlexAlign.Center)
      .margin({ top: 14 })

      // 音量
      Row() {
        Text('🔊')
          .fontSize(16)
          .fontColor('#666666')
        Slider({ value: this.volume * 100, min: 0, max: 100, step: 1 })
          .layoutWeight(1)
          .margin({ left: 8, right: 8 })
          .onChange((value: number) => {
            this.onVolume(value / 100.0);
          })
      }
      .width('100%')
      .padding({ left: 24, right: 24 })
      .margin({ top: 6, bottom: 12 })
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F7F9FC')
  }
}