import { IMusicSource, SearchResult } from '../net/MusicSource';
import { MusicSourceType } from '../model/Song';
import { NeteaseSource } from '../net/NeteaseSource';
import { QqSource } from '../net/QqSource';
import { KuwoSource } from '../net/KuwoSource';
import { KugouSource } from '../net/KugouSource';
import { YinyuekuSource } from '../net/YinyuekuSource';
import { MiguSource } from '../net/MiguSource';

/**
 * 搜索视图模型骨架 —— 聚合多音源，对应原 musicdl_gui / search_page 的多源搜索调度。
 * TODO: 页面接入本 VM 后，替换 Index 中的 mock 数据。
 */
export class SearchViewModel {
  private readonly sources: IMusicSource[] = [
    new NeteaseSource(),
    new QqSource(),
    new KuwoSource(),
    new KugouSource(),
    new YinyuekuSource(),
    new MiguSource()
  ];

  getSource(type: MusicSourceType): IMusicSource | undefined {
    for (let i = 0; i < this.sources.length; i++) {
      if (this.sources[i].sourceType === type) {
        return this.sources[i];
      }
    }
    return undefined;
  }

  async search(type: MusicSourceType, keyword: string, page: number, limit: number): Promise<SearchResult> {
    const source: IMusicSource | undefined = this.getSource(type);
    if (source === undefined) {
      throw new Error('未找到音源: ' + type);
    }
    return source.search(keyword, page, limit);
  }
}