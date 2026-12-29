import { Song } from '../model/Song';
import { FormatUtil } from '../common/FormatUtil';

/**
 * 底部完整播放器：封面 + 歌名/歌手 + 进度条(可拖) + 上一首/播放暂停/下一首 + 收藏 + 歌词 + 音量。
 * 双击封面/信息区 → 打开全屏播放页(页2)；点 ♡ 收藏当前歌曲。
 */
@Component
export struct PlayerBar {
  @Prop currentSong: Song = new Song();
  @Prop isPlaying: boolean = false;
  @Prop positionMs: number = 0;
  @Prop durationMs: number = 0;
  @Prop volume: number = 0.8;
  @Prop showLyric: boolean = false;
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
  onLyric: () => void = () => {
  };
  /** 双击封面/信息区：打开全屏播放页（窄屏） */
  onOpen: () => void = () => {
  };
  /** 收藏/取消收藏当前歌曲 */
  favorite: () => void = () => {
  };

  build() {
    Column() {
      Row() {
        if (this.currentSong.coverUrl !== '') {
          Image(this.currentSong.coverUrl)
            .width(44)
            .height(44)
            .borderRadius(22)
            .objectFit(ImageFit.Cover)
            .backgroundColor('#E8E8E8')
        } else {
          Row() {
            Text('🎵')
              .fontSize(24)
              .fontColor('#666666')
          }
          .width(44)
          .height(44)
          .borderRadius(22)
          .backgroundColor('#E8E8E8')
          .justifyContent(FlexAlign.Center)
        }

        Column() {
          Text(this.currentSong.name === '' ? '未在播放' : this.currentSong.name)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor('#222222')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(this.currentSong.artist)
            .fontSize(11)
            .fontColor('#888888')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .margin({ top: 2 })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        .margin({ left: 10 })

        Text('⤢')
          .fontSize(16)
          .fontColor('#BBBBBB')
          .margin({ left: 6 })
      }
      .width('100%')
      .gesture(TapGesture({ count: 2 }).onAction(() => {
        this.onOpen();
      }))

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
      .margin({ top: 6 })

      Row() {
        Text('⏮')
          .fontSize(24)
          .onClick(() => {
            this.onPrev();
          })
        Text(this.isPlaying ? '⏸' : '▶')
          .fontSize(26)
          .margin({ left: 24, right: 24 })
          .onClick(() => {
            this.onToggle();
          })
        Text('⏭')
          .fontSize(24)
          .onClick(() => {
            this.onNext();
          })
        Blank()
        Text(this.isFavorite ? '♥' : '♡')
          .fontSize(20)
          .fontColor(this.isFavorite ? '#E2584D' : '#666666')
          .margin({ right: 14 })
          .onClick(() => {
            this.favorite();
          })
        Text('词')
          .fontSize(16)
          .fontColor(this.showLyric ? '#4A90E2' : '#666666')
          .margin({ right: 14 })
          .onClick(() => {
            this.onLyric();
          })
        Text('🔊')
          .fontSize(16)
        Slider({ value: this.volume * 100, min: 0, max: 100, step: 1 })
          .width(90)
          .onChange((value: number) => {
            this.onVolume(value / 100.0);
          })
      }
      .width('100%')
      .margin({ top: 4 })
    }
    .width('100%')
    .padding(12)
    .backgroundColor('#FFFFFF')
    .border({ width: { top: 1 }, color: '#EEEEEE' })
  }
}