import { Song } from '../model/Song';
import { FormatUtil } from '../common/FormatUtil';

/**
 * 搜索结果列表项：歌名 / 歌手·专辑 / 来源·时长·格式·大小 + 行内收藏(♡)与下载按钮。
 * 点内容播放；点 ♡ 收藏/取消收藏；点“下载”下载。
 */
@Component
export struct SongItem {
  @Prop song: Song = new Song();
  @Prop isFavorite: boolean = false;
  action: (song: Song) => void = () => {
  };
  download: (song: Song) => void = () => {
  };
  favorite: (song: Song) => void = () => {
  };

  private subInfo(): string {
    const a: string = this.song.album;
    return a === '' ? this.song.artist : (this.song.artist + ' · ' + a);
  }

  build() {
    Row() {
      Column() {
        Text(this.song.name)
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor('#222222')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.subInfo())
          .fontSize(12)
          .fontColor('#888888')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .margin({ top: 3 })
        Row() {
          Text(this.song.source)
            .fontSize(11)
            .fontColor('#4A90E2')
            .margin({ right: 8 })
          Text(FormatUtil.formatDuration(this.song.duration))
            .fontSize(11)
            .fontColor('#999999')
            .margin({ right: 8 })
          Text(this.song.format === '' ? '' : this.song.format.toUpperCase())
            .fontSize(11)
            .fontColor('#999999')
            .margin({ right: 8 })
          Text(FormatUtil.formatSize(this.song.sizeBytes))
            .fontSize(11)
            .fontColor('#999999')
        }
        .margin({ top: 3 })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .onClick(() => {
        this.action(this.song);
      })

      Text(this.isFavorite ? '♥' : '♡')
        .fontSize(22)
        .fontColor(this.isFavorite ? '#E2584D' : '#BBBBBB')
        .width(38)
        .textAlign(TextAlign.Center)
        .onClick(() => {
          this.favorite(this.song);
        })

      Button('下载')
        .fontSize(12)
        .height(30)
        .padding({ left: 12, right: 12 })
        .backgroundColor('#3CB371')
        .onClick(() => {
          this.download(this.song);
        })
    }
    .width('100%')
    .padding({ left: 16, right: 12, top: 10, bottom: 10 })
  }
}