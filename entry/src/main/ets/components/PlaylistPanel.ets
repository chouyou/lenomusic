import { Song } from '../model/Song';
import { FormatUtil } from '../common/FormatUtil';

/**
 * 播放列表页(页3) —— 手机全屏页与平板宽屏右栏共用。
 * 展示「我的播放列表 / 收藏」：当前曲目高亮，点击切歌，右上角支持清空。
 * 顶部：‹ 返回播放页(页2) / 标题 / 清空。
 * 工具行：全选复选框 + 「全部播放(播放选中歌曲)」按钮。
 * 每首歌左侧带多选框，用于挑选要播放的歌曲。
 */
@Component
export struct PlaylistPanel {
  @Prop songs: Song[] = [];
  @Prop currentIndex: number = -1;
  @Prop title: string = '播放列表';
  @Prop compact: boolean = false;
  onPick: (index: number) => void = () => {
  };
  onClear: () => void = () => {
  };
  onBack: () => void = () => {
  };
  /** 播放选中歌曲（未选中时由外层回退为全部） */
  onPlayAll: () => void = () => {
  };
  /** 切换某首歌的勾选 */
  onToggleSelect: (index: number) => void = () => {
  };
  /** 全选 / 取消全选 */
  onToggleSelectAll: () => void = () => {
  };
  /** 取消收藏（从播放列表移除） */
  onRemove: (index: number) => void = () => {
  };
  /** 导出播放列表为 json 文件 */
  onExport: () => void = () => {
  };
  /** 从 json 文件导入播放列表 */
  onImport: () => void = () => {
  };
  /** 批量导入本地音频文件 */
  onImportSongs: () => void = () => {
  };

  /** 右上角「更多」菜单：清空 / 导出列表 / 导入列表 / 导入歌曲 */
  @Builder
  menuBuilder() {
    Menu() {
      MenuItem({ content: '清空' })
        .enabled(this.songs.length > 0)
        .onClick(() => {
          this.onClear();
        })
      MenuItem({ content: '导出列表' })
        .enabled(this.songs.length > 0)
        .onClick(() => {
          this.onExport();
        })
      MenuItem({ content: '导入列表' })
        .onClick(() => {
          this.onImport();
        })
      MenuItem({ content: '导入歌曲' })
        .onClick(() => {
          this.onImportSongs();
        })
    }
  }

  private selectedCount(): number {
    let c: number = 0;
    for (let i = 0; i < this.songs.length; i++) {
      if (this.songs[i].selected) {
        c++;
      }
    }
    return c;
  }

  private allSelected(): boolean {
    return this.songs.length > 0 && this.selectedCount() === this.songs.length;
  }

  build() {
    Column() {
      Row() {
        if (this.compact) {
          Text('')
            .width(48)
        } else {
          Text('‹')
            .fontSize(28)
            .fontColor('#333333')
            .width(48)
            .onClick(() => {
              this.onBack();
            })
        }
        Text(this.title + ' (' + this.songs.length.toString() + ')')
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor('#333333')
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
        Text('⋮')
          .fontSize(22)
          .fontWeight(FontWeight.Bold)
          .fontColor('#333333')
          .width(48)
          .textAlign(TextAlign.End)
          .bindMenu(this.menuBuilder)
      }
      .width('100%')
      .padding({ left: 12, right: 12, top: 10, bottom: 6 })

      if (this.songs.length > 0) {
        Row() {
          // 全选复选框
          Row() {
            Text(this.allSelected() ? '✓' : '')
              .fontSize(13)
              .fontColor('#FFFFFF')
              .width(20)
              .height(20)
              .textAlign(TextAlign.Center)
              .borderRadius(4)
              .backgroundColor(this.allSelected() ? '#4A90E2' : '#FFFFFF')
              .border({ width: 1, color: this.allSelected() ? '#4A90E2' : '#CCCCCC' })
            Text(this.allSelected() ? '取消' : '全选')
              .fontSize(14)
              .fontColor('#333333')
              .margin({ left: 8 })
          }
          .onClick(() => {
            this.onToggleSelectAll();
          })
          Blank()
          Button() {
            Row() {
              Text('▶')
                .fontSize(14)
                .fontColor('#FFFFFF')
              Text(this.selectedCount() > 0
                ? ('播放选中 ' + this.selectedCount().toString() + ' 首')
                : '全部播放')
                .fontSize(14)
                .fontColor('#FFFFFF')
                .margin({ left: 6 })
            }
          }
          .height(36)
          .padding({ left: 18, right: 18 })
          .backgroundColor('#4A90E2')
          .borderRadius(18)
          .onClick(() => {
            this.onPlayAll();
          })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 4, bottom: 8 })
      }

      if (this.songs.length === 0) {
        Column() {
          Text('播放列表为空')
            .fontSize(14)
            .fontColor('#999999')
          Text('在搜索页点击歌曲右侧 ♡ 收藏喜欢的歌曲')
            .fontSize(12)
            .fontColor('#BBBBBB')
            .margin({ top: 6 })
        }
        .layoutWeight(1)
        .width('100%')
        .justifyContent(FlexAlign.Center)
      } else {
        List() {
          ForEach(this.songs, (item: Song, idx: number) => {
            ListItem() {
              Row() {
                Text(item.selected ? '✓' : '')
                  .fontSize(13)
                  .fontColor('#FFFFFF')
                  .width(20)
                  .height(20)
                  .textAlign(TextAlign.Center)
                  .borderRadius(4)
                  .backgroundColor(item.selected ? '#4A90E2' : '#FFFFFF')
                  .border({ width: 1, color: item.selected ? '#4A90E2' : '#CCCCCC' })
                  .onClick(() => {
                    this.onToggleSelect(idx);
                  })
                Text((idx + 1).toString())
                  .fontSize(13)
                  .fontColor(idx === this.currentIndex ? '#4A90E2' : '#999999')
                  .width(28)
                  .textAlign(TextAlign.Center)
                  .margin({ left: 8 })
                Column() {
                  Text(item.name)
                    .fontSize(15)
                    .fontWeight(idx === this.currentIndex ? FontWeight.Bold : FontWeight.Normal)
                    .fontColor(idx === this.currentIndex ? '#4A90E2' : '#222222')
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text(item.artist)
                    .fontSize(11)
                    .fontColor('#888888')
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .margin({ top: 2 })
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)
                .margin({ left: 4 })
                Text(FormatUtil.formatDuration(item.duration))
                  .fontSize(11)
                  .fontColor('#999999')
                Text('♥')
                  .fontSize(22)
                  .fontColor('#E2584D')
                  .width(38)
                  .textAlign(TextAlign.Center)
                  .onClick(() => {
                    this.onRemove(idx);
                  })
              }
              .width('100%')
              .padding({ left: 8, right: 16, top: 10, bottom: 10 })
              .onClick(() => {
                this.onPick(idx);
              })
            }
          }, (item: Song, idx: number) => item.id + '@' + item.source + '#' + idx.toString() + '#'
            + (item.selected ? '1' : '0'))
        }
        .layoutWeight(1)
        .width('100%')
        .divider({ strokeWidth: 1, color: '#F0F0F0' })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#FFFFFF')
  }
}