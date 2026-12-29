import { common } from '@kit.AbilityKit';
import { promptAction } from '@kit.ArkUI';
import { picker, fileIo } from '@kit.CoreFileKit';
import { Song, MusicSourceType } from '../model/Song';
import { SongItem } from '../components/SongItem';
import { PlayerBar } from '../components/PlayerBar';
import { NowPlaying } from '../components/NowPlaying';
import { PlaylistPanel } from '../components/PlaylistPanel';
import { SearchViewModel } from '../viewmodel/SearchViewModel';
import { SearchResult, IMusicSource, LyricLine } from '../net/MusicSource';
import { PlayerService } from '../service/PlayerService';
import { DownloadService } from '../service/DownloadService';
import { BackgroundTaskService } from '../service/BackgroundTaskService';
import { AvSessionService } from '../service/AvSessionService';
import { PlayState, PlayStatus } from '../model/PlayState';
import { CryptoSelfTest } from '../crypto/CryptoSelfTest';
import { Logger } from '../common/Logger';
import { AppConstants } from '../common/Constants';
import { SettingsStore } from '../common/SettingsStore';
import { PlaylistIO } from '../service/PlaylistIO';
import { RecommendService } from '../service/RecommendService';

/**
 * 首页：一次搜索并行聚合 5 个音源 → 合并列表；顶部标签为「结果过滤」(全部/网易/QQ/酷我/酷狗/悦库)。
 * 三页（窄屏）：
 *   - 页1 home 搜索列表：底部迷你播放条；双击播放条 或 点右上 › 进入页2。
 *   - 页2 now  播放+歌词：顶部 ‹ 返回页1，♡ 收藏，› 进入页3。
 *   - 页3 queue 播放列表(我的收藏)：顶部 ‹ 返回页2，右侧 清空。
 * 收藏：搜索结果/底部播放条/播放页均可点 ♡，将歌曲加入「我的播放列表」，页3展示并播放该列表。
 * 宽屏(≥840vp)双栏：左栏列表，右栏「播放 / 队列」Tab 常驻详情。
 */
@Entry
@Component
struct Index {
  @State keyword: string = '';
  /** 最近搜索历史（最多 10 条） */
  @State searchHistory: string[] = [];
  /** 是否显示搜索历史浮层（聚焦搜索框时） */
  @State showHistory: boolean = false;
  @State filter: string = 'all';
  @State allSongs: Song[] = [];
  @State songs: Song[] = [];
  /** 首页推荐歌曲（网易每日推荐新歌 + 咪咕推荐，合并去重） */
  @State recommendSongs: Song[] = [];
  @State recommendLoading: boolean = false;
  @State currentSong: Song = new Song();
  @State isPlaying: boolean = false;
  @State loading: boolean = false;
  @State positionMs: number = 0;
  @State durationMs: number = 0;
  @State volume: number = 0.8;
  @State lyrics: LyricLine[] = [];
  @State currentLyricIndex: number = -1;
  @State isWide: boolean = false;
  /** 我的播放列表 / 收藏（页3展示） */
  @State favorites: Song[] = [];
  /** 窄屏页面：home（搜索列表）/ now（播放页）/ queue（播放列表页） */
  @State page: string = 'home';
  /** 宽屏右栏 Tab：now（播放）/ queue（队列） */
  @State wideTab: string = 'now';

  private vm: SearchViewModel = new SearchViewModel();
  private recommender: RecommendService = new RecommendService();
  private player: PlayerService = new PlayerService();
  private downloader: DownloadService = new DownloadService();
  private bgTask: BackgroundTaskService = new BackgroundTaskService();
  private avSessionSvc: AvSessionService = new AvSessionService();
  /** 实际播放队列（可能来自搜索结果或收藏列表） */
  private queue: Song[] = [];
  private currentIndex: number = -1;
  /** avSession 同步节流：timeUpdate 高频，避免每次都走跨进程 IPC 拖垮播放回调 */
  private lastAvSyncTs: number = 0;
  private lastAvStatus: string = '';

  private sources: MusicSourceType[] = [
    MusicSourceType.NETEASE,
    MusicSourceType.QQ,
    MusicSourceType.KUWO,
    MusicSourceType.KUGOU,
    MusicSourceType.YINYUEKU,
    MusicSourceType.MIGU
  ];
  private filterKeys: string[] = ['all', 'netease', 'qq', 'kuwo', 'kugou', 'yinyueku', 'migu'];

  aboutToAppear(): void {
    this.player.setListener((s: PlayState) => {
      this.isPlaying = (s.status === PlayStatus.PLAYING);
      this.positionMs = s.positionMs;
      this.durationMs = s.durationMs;
      this.syncLyricIndex();
      // avSession 同步节流：状态变化立即同步，否则进度最多每 1s 同步一次（timeUpdate 回调频率很高）
      const now: number = Date.now();
      if (s.status !== this.lastAvStatus || now - this.lastAvSyncTs >= 1000) {
        this.lastAvStatus = s.status;
        this.lastAvSyncTs = now;
        this.avSessionSvc.setPlaybackState(s.status, s.positionMs, s.durationMs);
      }
    });
    this.player.setErrorListener((code: number, msg: string) => {
      Logger.error(AppConstants.TAG, 'AVPlayer error code=' + code + ' msg=' + msg);
      promptAction.showToast({ message: '播放出错(' + code + ')：' + msg, duration: 5000 });
    });
    this.player.setCompletedListener(() => {
      // 当前曲目结束（completed 或结尾看门狗兜底）：列表循环播放下一首
      Logger.info(AppConstants.TAG, '[auto-next] end -> next, index=' +
        this.currentIndex.toString() + ' queue=' + this.queue.length.toString());
      this.next();
    });
    try {
      const bgCtx = getContext(this) as common.UIAbilityContext;
      this.bgTask.init(bgCtx);
    } catch (e) {
      Logger.warn(AppConstants.TAG, 'init background task failed');
    }
    this.initAvSession();
    this.initSettings();
    this.loadRecommend();
  }

  /** 加载首页推荐：网易每日推荐新歌 + 咪咕推荐，合并去重 */
  private async loadRecommend(): Promise<void> {
    this.recommendLoading = true;
    try {
      this.recommendSongs = await this.recommender.load(15);
    } catch (e) {
      this.recommendSongs = [];
      Logger.warn(AppConstants.TAG, 'load recommend failed: ' + JSON.stringify(e));
    }
    this.recommendLoading = false;
  }

  /** 按顶部当前音源标签过滤推荐列表（all=全部） */
  private filteredRecommend(): Song[] {
    if (this.filter === 'all') {
      return this.recommendSongs;
    }
    const list: Song[] = [];
    for (let i = 0; i < this.recommendSongs.length; i++) {
      if (this.recommendSongs[i].source === this.filter) {
        list.push(this.recommendSongs[i]);
      }
    }
    return list;
  }

  private playRecommend(index: number): void {
    this.playFromQueue(this.filteredRecommend(), index, true);
  }

  private async initAvSession(): Promise<void> {
    try {
      const ctx = getContext(this) as common.UIAbilityContext;
      await this.avSessionSvc.init(ctx);
      this.avSessionSvc.registerController(
        () => {
          if (!this.isPlaying) {
            this.toggle();
          }
        },
        () => {
          if (this.isPlaying) {
            this.toggle();
          }
        },
        () => {
          this.player.stop();
        },
        () => {
          this.next();
        },
        () => {
          this.prev();
        },
        (ms: number) => {
          this.seek(ms);
        }
      );
    } catch (e) {
      Logger.warn(AppConstants.TAG, 'init avsession failed');
    }
  }

  aboutToDisappear(): void {
    this.bgTask.stop();
    this.avSessionSvc.destroy();
  }

  private async initSettings(): Promise<void> {
    try {
      const ctx = getContext(this) as common.UIAbilityContext;
      await SettingsStore.init(ctx);
      const vol: number = await SettingsStore.getNumber('volume', 0.8);
      this.volume = vol;
      this.player.setVolume(vol);
      const favJson: string = await SettingsStore.getString('favorites', '');
      this.favorites = this.parseFavorites(favJson);
      const histJson: string = await SettingsStore.getString('search_history', '');
      this.searchHistory = this.parseSearchHistory(histJson);
    } catch (e) {
      Logger.warn(AppConstants.TAG, 'initSettings failed');
    }
  }

  /** 解析搜索历史 JSON（字符串数组，最多 10 条） */
  private parseSearchHistory(json: string): string[] {
    const list: string[] = [];
    if (json === '') {
      return list;
    }
    try {
      const arr: string[] = JSON.parse(json) as string[];
      for (let i = 0; i < arr.length && list.length < 10; i++) {
        const w: string = arr[i];
        if (w !== undefined && w !== '') {
          list.push(w);
        }
      }
    } catch (e) {
      Logger.warn(AppConstants.TAG, 'parse search history failed');
    }
    return list;
  }

  /** 记录一次搜索关键词（去重、最新在前、最多 10 条） */
  private addSearchHistory(kw: string): void {
    const word: string = kw.trim();
    if (word === '') {
      return;
    }
    const list: string[] = [];
    list.push(word);
    for (let i = 0; i < this.searchHistory.length && list.length < 10; i++) {
      if (this.searchHistory[i] !== word) {
        list.push(this.searchHistory[i]);
      }
    }
    this.searchHistory = list;
    this.saveSearchHistory();
  }

  private saveSearchHistory(): void {
    try {
      SettingsStore.putString('search_history', JSON.stringify(this.searchHistory));
    } catch (e) {
      Logger.warn(AppConstants.TAG, 'save search history failed');
    }
  }

  private selectHistory(word: string): void {
    this.keyword = word;
    this.showHistory = false;
    this.doSearch();
  }

  private clearSearchHistory(): void {
    this.searchHistory = [];
    this.showHistory = false;
    this.saveSearchHistory();
  }

  /** 从持久化 JSON 恢复「我的播放列表」 */
  private parseFavorites(json: string): Song[] {
    const list: Song[] = [];
    if (json === '') {
      return list;
    }
    try {
      const arr: Song[] = JSON.parse(json) as Song[];
      for (let i = 0; i < arr.length; i++) {
        const o: Song = arr[i];
        const s: Song = new Song();
        s.id = o.id;
        s.name = o.name;
        s.artist = o.artist;
        s.album = o.album;
        s.source = o.source;
        s.duration = o.duration;
        s.format = o.format;
        s.sizeBytes = o.sizeBytes;
        s.coverUrl = o.coverUrl;
        s.extra = o.extra;
        s.localPath = o.localPath === undefined ? '' : o.localPath;
        s.selected = o.selected === true;
        list.push(s);
      }
    } catch (e) {
      Logger.warn(AppConstants.TAG, 'parse favorites failed');
    }
    return list;
  }

  /** 持久化「我的播放列表」 */
  private saveFavorites(): void {
    SettingsStore.putString('favorites', JSON.stringify(this.favorites));
  }

  private filterName(key: string): string {
    if (key === 'all') {
      return '全部';
    }
    if (key === 'netease') {
      return '网易';
    }
    if (key === 'qq') {
      return 'QQ';
    }
    if (key === 'kuwo') {
      return '酷我';
    }
    if (key === 'kugou') {
      return '酷狗';
    }
    if (key === 'yinyueku') {
      return '悦库';
    }
    if (key === 'migu') {
      return '咪咕';
    }
    return key;
  }

  private applyFilter(): void {
    const list: Song[] = [];
    if (this.filter === 'all') {
      for (let i = 0; i < this.allSongs.length; i++) {
        list.push(this.allSongs[i]);
      }
    } else {
      for (let i = 0; i < this.allSongs.length; i++) {
        if (this.allSongs[i].source === this.filter) {
          list.push(this.allSongs[i]);
        }
      }
    }
    // 按文件大小从大到小排列（大的/无损在前）
    list.sort((a: Song, b: Song) => b.sizeBytes - a.sizeBytes);
    this.songs = list;
  }

  private doMockSearch(): void {
    const list: Song[] = [];
    const base: string = this.keyword === '' ? '示例歌曲' : this.keyword;
    for (let i = 1; i <= 8; i++) {
      const item = new Song();
      item.id = 'mock-' + i;
      item.name = base + ' ' + i;
      item.artist = '示例歌手';
      item.album = '示例专辑';
      item.source = MusicSourceType.KUWO;
      item.duration = 200 + i;
      item.format = 'mp3';
      item.sizeBytes = 5000000 + i * 100000;
      list.push(item);
    }
    this.filter = 'all';
    this.allSongs = list;
    this.songs = list;
  }

  private async searchAndAppend(src: MusicSourceType): Promise<void> {
    try {
      const r: SearchResult = await this.vm.search(src, this.keyword, 1, 15);
      Logger.info(AppConstants.TAG, '[search] ' + src + ' -> ' + r.songs.length);
      if (r.songs.length > 0) {
        for (let i = 0; i < r.songs.length; i++) {
          this.allSongs.push(r.songs[i]);
        }
        this.applyFilter();
      }
    } catch (e) {
      Logger.error(AppConstants.TAG, '[search] ' + src + ' error: ' + JSON.stringify(e));
    }
  }

  private async doSearch(): Promise<void> {
    if (this.keyword.trim() === '') {
      promptAction.showToast({ message: '请输入搜索关键词' });
      return;
    }
    this.addSearchHistory(this.keyword);
    this.showHistory = false;
    this.loading = true;
    this.allSongs = [];
    this.songs = [];
    this.filter = 'all';
    const tasks: Promise<void>[] = [];
    for (let i = 0; i < this.sources.length; i++) {
      tasks.push(this.searchAndAppend(this.sources[i]));
    }
    await Promise.all(tasks);
    if (this.allSongs.length === 0) {
      this.doMockSearch();
    }
    this.loading = false;
  }

  private syncLyricIndex(): void {
    if (this.lyrics.length === 0) {
      return;
    }
    let idx: number = 0;
    for (let i = 0; i < this.lyrics.length; i++) {
      if (this.lyrics[i].timeMs <= this.positionMs) {
        idx = i;
      } else {
        break;
      }
    }
    this.currentLyricIndex = idx;
  }

  private async loadLyric(song: Song, src: IMusicSource): Promise<void> {
    try {
      this.lyrics = await src.getLyric(song);
      this.currentLyricIndex = -1;
      this.syncLyricIndex();
    } catch (e) {
      this.lyrics = [];
    }
  }

  /** 判断歌曲是否已在收藏列表 */
  private isFavorite(song: Song): boolean {
    if (song.id === '') {
      return false;
    }
    for (let i = 0; i < this.favorites.length; i++) {
      if (this.favorites[i].id === song.id && this.favorites[i].source === song.source) {
        return true;
      }
    }
    return false;
  }

  /** 当前播放歌曲在收藏列表中的索引（用于页3高亮） */
  private favoriteIndex(): number {
    for (let i = 0; i < this.favorites.length; i++) {
      if (this.favorites[i].id === this.currentSong.id && this.favorites[i].source === this.currentSong.source) {
        return i;
      }
    }
    return -1;
  }

  /** 收藏 / 取消收藏 */
  private toggleFavorite(song: Song): void {
    if (song.id === '') {
      return;
    }
    if (this.isFavorite(song)) {
      this.favorites = this.favorites.filter((s: Song) => !(s.id === song.id && s.source === song.source));
      promptAction.showToast({ message: '已从播放列表移除' });
    } else {
      this.favorites = this.favorites.concat([song]);
      promptAction.showToast({ message: '已加入播放列表' });
    }
    this.saveFavorites();
  }

  /** 从指定队列的某一首开始播放；openNowPage=true 时窄屏自动切到播放页(页2) */
  private async playFromQueue(list: Song[], index: number, openNowPage: boolean): Promise<void> {
    if (index < 0 || index >= list.length) {
      return;
    }
    const song: Song = list[index];
    const useLocal: boolean = song.localPath !== '' && this.localExists(song.localPath);
    try {
      let url: string = '';
      if (useLocal) {
        url = song.localPath;
      } else {
        url = await this.resolvePlayUrl(song);
        if (url === '') {
          promptAction.showToast({
            message: '该歌曲因版权/登录限制，多个音源均无法获取播放地址',
            duration: 4000
          });
          return;
        }
      }
      this.queue = list.slice();
      this.currentIndex = index;
      this.currentSong = song;
      this.durationMs = song.duration * 1000;
      this.positionMs = 0;
      this.lyrics = [];
      this.currentLyricIndex = -1;
      if (!this.isWide && openNowPage) {
        this.page = 'now';
      }
      if (useLocal) {
        await this.player.playLocal(url, song.duration * 1000);
      } else {
        await this.player.playUrl(url, song.duration * 1000);
      }
      this.bgTask.start();
      this.avSessionSvc.setMetadata(song);
      const src: IMusicSource | undefined = this.vm.getSource(song.source);
      if (src !== undefined) {
        this.loadLyric(song, src);
      }
    } catch (e) {
      Logger.error(AppConstants.TAG, 'play failed: ' + JSON.stringify(e));
      promptAction.showToast({ message: '播放失败，请检查网络后重试', duration: 3000 });
    }
  }

  /**
   * 取播放直链：先本源；若本源失败（如酷我部分歌曲“已过期/需登录/VIP/版权受限”），
   * 用“歌名+歌手”在其它的音源里回退搜索并取第一首能播的直链。
   */
  private async resolvePlayUrl(song: Song): Promise<string> {
    const ownSrc: IMusicSource | undefined = this.vm.getSource(song.source);
    if (ownSrc !== undefined) {
      try {
        const info = await ownSrc.getPlayInfo(song);
        if (this.isPlayableUrl(info.url)) {
          return info.url;
        }
      } catch (e) {
        Logger.warn(AppConstants.TAG, 'own source play info failed: ' + song.name);
      }
    }
    const keyword: string = (song.name + ' ' + song.artist).trim();
    const others: MusicSourceType[] = this.sources.filter((t: MusicSourceType) => t !== song.source);
    for (let i = 0; i < others.length; i++) {
      const src: IMusicSource | undefined = this.vm.getSource(others[i]);
      if (src === undefined) {
        continue;
      }
      try {
        const res: SearchResult = await src.search(keyword, 1, 5);
        for (let k = 0; k < res.songs.length; k++) {
          try {
            const info = await src.getPlayInfo(res.songs[k]);
            if (this.isPlayableUrl(info.url)) {
              Logger.info(AppConstants.TAG, 'fallback source ' + others[i] + ' for: ' + song.name);
              return info.url;
            }
          } catch (e2) {
            // 尝试下一个候选
          }
        }
      } catch (e3) {
        Logger.warn(AppConstants.TAG, 'fallback search failed on ' + others[i]);
      }
    }
    return '';
  }

  private isPlayableUrl(url: string): boolean {
    return url !== '' && url.indexOf('http') === 0;
  }

  private playSong(song: Song): void {
    let idx: number = -1;
    for (let i = 0; i < this.songs.length; i++) {
      if (this.songs[i].id === song.id && this.songs[i].source === song.source) {
        idx = i;
        break;
      }
    }
    this.playFromQueue(this.songs, idx < 0 ? 0 : idx, true);
  }

  private next(): void {
    if (this.queue.length === 0) {
      return;
    }
    this.playFromQueue(this.queue, (this.currentIndex + 1) % this.queue.length, false);
  }

  private prev(): void {
    if (this.queue.length === 0) {
      return;
    }
    this.playFromQueue(this.queue, (this.currentIndex - 1 + this.queue.length) % this.queue.length, false);
  }

  private async toggle(): Promise<void> {
    if (this.isPlaying) {
      await this.player.pause();
    } else {
      await this.player.resume();
    }
  }

  private seek(ms: number): void {
    this.player.seek(ms);
    this.positionMs = ms;
  }

  private setVol(v: number): void {
    this.volume = v;
    this.player.setVolume(v);
    SettingsStore.putNumber('volume', v);
  }

  private openNow(): void {
    this.page = 'now';
  }

  /** 手指横滑切换页面：左滑 1→2→3，右滑 3→2→1 */
  private onSwipeEnd(offsetX: number): void {
    if (Math.abs(offsetX) < 60) {
      return;
    }
    const order: string[] = ['home', 'now', 'queue'];
    let i: number = order.indexOf(this.page);
    if (i < 0) {
      i = 0;
    }
    if (offsetX < 0) {
      // 左滑：进入下一页
      i = Math.min(i + 1, order.length - 1);
    } else {
      // 右滑：返回上一页
      i = Math.max(i - 1, 0);
    }
    this.page = order[i];
  }

  private clearFavorites(): void {
    this.favorites = [];
    this.saveFavorites();
  }

  /** 导出「我的播放列表」为 JSON 文件（用户自选存储位置） */
  private async exportPlaylist(): Promise<void> {
    if (this.favorites.length === 0) {
      promptAction.showToast({ message: '播放列表为空，无可导出内容' });
      return;
    }
    try {
      const ctx = getContext(this) as common.UIAbilityContext;
      const uri: string = await PlaylistIO.exportToFile(ctx, this.favorites);
      if (uri === '') {
        return;
      }
      promptAction.showToast({ message: '已导出 ' + this.favorites.length.toString() + ' 首歌曲' });
      Logger.info(AppConstants.TAG, 'playlist exported: ' + uri);
    } catch (e) {
      Logger.error(AppConstants.TAG, 'export playlist failed: ' + JSON.stringify(e));
      promptAction.showToast({ message: '导出失败，请重试' });
    }
  }

  /** 从 JSON 文件导入播放列表并合并到现有列表（按 id+源去重） */
  private async importPlaylist(): Promise<void> {
    try {
      const ctx = getContext(this) as common.UIAbilityContext;
      const list: Song[] = await PlaylistIO.importFromFile(ctx);
      if (list.length === 0) {
        return;
      }
      const merged: Song[] = this.favorites.slice();
      let added: number = 0;
      for (let i = 0; i < list.length; i++) {
        const s: Song = list[i];
        let exists: boolean = false;
        for (let j = 0; j < merged.length; j++) {
          if (merged[j].id === s.id && merged[j].source === s.source) {
            exists = true;
            break;
          }
        }
        if (!exists) {
          merged.push(s);
          added++;
        }
      }
      this.favorites = merged;
      this.saveFavorites();
      promptAction.showToast({ message: '成功导入 ' + added.toString() + ' 首歌曲' });
    } catch (e) {
      Logger.error(AppConstants.TAG, 'import playlist failed: ' + JSON.stringify(e));
      promptAction.showToast({ message: '导入失败，请检查文件格式' });
    }
  }

  /** 取消收藏：从播放列表移除指定歌曲 */
  private removeFavorite(index: number): void {
    if (index < 0 || index >= this.favorites.length) {
      return;
    }
    this.favorites = this.favorites.filter((_: Song, i: number) => i !== index);
    this.saveFavorites();
    promptAction.showToast({ message: '已取消收藏' });
  }

  /** 切换某首收藏歌曲的勾选状态 */
  private toggleSelect(index: number): void {
    if (index < 0 || index >= this.favorites.length) {
      return;
    }
    this.favorites[index].selected = !this.favorites[index].selected;
    this.favorites = this.favorites.slice();
    this.saveFavorites();
  }

  /** 全选 / 取消全选 */
  private toggleSelectAll(): void {
    if (this.favorites.length === 0) {
      return;
    }
    const v: boolean = !this.isAllSelected();
    for (let i = 0; i < this.favorites.length; i++) {
      this.favorites[i].selected = v;
    }
    this.favorites = this.favorites.slice();
    this.saveFavorites();
  }

  private isAllSelected(): boolean {
    if (this.favorites.length === 0) {
      return false;
    }
    for (let i = 0; i < this.favorites.length; i++) {
      if (!this.favorites[i].selected) {
        return false;
      }
    }
    return true;
  }

  private selectedFavorites(): Song[] {
    return this.favorites.filter((s: Song) => s.selected);
  }

  /** 全部播放：优先播放选中的歌曲；未选中时回退为整个收藏列表 */
  private playSelectedOrAll(openNowPage: boolean): void {
    let list: Song[] = this.selectedFavorites();
    if (list.length === 0) {
      list = this.favorites.slice();
    }
    if (list.length === 0) {
      return;
    }
    this.playFromQueue(list, 0, openNowPage);
    if (!this.isWide && openNowPage) {
      this.page = 'now';
    }
    if (this.isWide) {
      this.wideTab = 'now';
    }
  }

  private async downloadSong(song: Song): Promise<void> {
    const src: IMusicSource | undefined = this.vm.getSource(song.source);
    if (src === undefined) {
      return;
    }
    try {
      const ctx = getContext(this) as common.UIAbilityContext;
      const path: string = await this.downloader.downloadSong(ctx, src, song);
      if (path === '') {
        // 用户取消选择保存目录
        return;
      }
      // 记录本地路径，并自动加入播放列表（若已存在则更新其本地路径）
      song.localPath = path;
      let found: boolean = false;
      for (let i = 0; i < this.favorites.length; i++) {
        if (this.favorites[i].id === song.id && this.favorites[i].source === song.source) {
          this.favorites[i].localPath = path;
          found = true;
          break;
        }
      }
      if (!found) {
        this.favorites = this.favorites.concat([song]);
      } else {
        this.favorites = this.favorites.slice();
      }
      this.saveFavorites();
      promptAction.showToast({ message: '下载完成并加入播放列表' });
      Logger.info(AppConstants.TAG, 'downloaded & added to playlist: ' + path);
    } catch (e) {
      promptAction.showToast({ message: '下载失败（详见日志）' });
      Logger.error(AppConstants.TAG, 'download failed: ' + JSON.stringify(e));
    }
  }

  /** 判断本地文件是否仍存在（对选择器 uri 用 openSync 探测，accessSync 不支持 uri） */
  private localExists(path: string): boolean {
    if (path === '') {
      return false;
    }
    let f: fileIo.File | undefined = undefined;
    try {
      f = fileIo.openSync(path, fileIo.OpenMode.READ_ONLY);
      return true;
    } catch (e) {
      return false;
    } finally {
      if (f !== undefined) {
        try {
          fileIo.closeSync(f);
        } catch (e2) {
          Logger.warn(AppConstants.TAG, 'close probe file failed');
        }
      }
    }
  }

  /** 批量导入本地音频文件到播放列表 */
  private async importSongs(): Promise<void> {
    const options: picker.DocumentSelectOptions = new picker.DocumentSelectOptions();
    options.maxSelectNumber = 100;
    options.fileSuffixFilters = ['音频文件|.mp3,.flac,.m4a,.ogg,.ape,.wav,.aac'];
    const documentPicker: picker.DocumentViewPicker =
      new picker.DocumentViewPicker(getContext(this) as common.UIAbilityContext);
    let uris: string[] = [];
    try {
      uris = await documentPicker.select(options);
    } catch (e) {
      Logger.warn(AppConstants.TAG, 'import songs canceled: ' + JSON.stringify(e));
      return;
    }
    if (uris === undefined || uris.length === 0) {
      return;
    }
    const merged: Song[] = this.favorites.slice();
    let added: number = 0;
    for (let i = 0; i < uris.length; i++) {
      const uri: string = uris[i];
      let exists: boolean = false;
      for (let j = 0; j < merged.length; j++) {
        if (merged[j].localPath === uri) {
          exists = true;
          break;
        }
      }
      if (exists) {
        continue;
      }
      const s: Song = new Song();
      s.id = uri;
      s.name = Index.fileBaseName(uri);
      s.artist = '';
      s.source = MusicSourceType.LOCAL;
      s.localPath = uri;
      s.duration = 0;
      merged.push(s);
      added++;
    }
    this.favorites = merged;
    this.saveFavorites();
    promptAction.showToast({ message: '成功导入 ' + added.toString() + ' 首本地歌曲' });
  }

  private static fileBaseName(uri: string): string {
    let p: string = uri;
    const slash: number = p.lastIndexOf('/');
    if (slash >= 0) {
      p = p.substring(slash + 1);
    }
    // uri 中中文等为百分号编码（如 %E6%83…），这里解码为可读文本
    try {
      p = decodeURIComponent(p);
    } catch (e) {
      Logger.warn(AppConstants.TAG, 'decode file name failed');
    }
    const dot: number = p.lastIndexOf('.');
    if (dot > 0) {
      p = p.substring(0, dot);
    }
    return p === '' ? '本地歌曲' : p;
  }

  private async runSelfTest(): Promise<void> {
    const report: string = await CryptoSelfTest.run();
    promptAction.showToast({ message: report, duration: 10000 });
  }

  @Builder
  headerBar() {
    Row() {
      Text('LenoMusic')
        .fontSize(24)
        .fontWeight(FontWeight.Bold)
        .fontColor('#222222')
        .gesture(LongPressGesture().onAction(() => {
          this.runSelfTest();
        }))
      Blank()
      Row() {
        Text('多元聚合 · 鸿蒙版')
          .fontSize(12)
          .fontColor('#888888')
          .margin({ right: 4 })
        Text('›')
          .fontSize(26)
          .fontColor('#333333')
          .width(40)
          .textAlign(TextAlign.End)
      }
      .onClick(() => {
        this.openNow();
      })
    }
    .width('100%')
    .padding(16)
  }

  @Builder
  filterBar() {
    Scroll() {
      Row() {
        ForEach(this.filterKeys, (key: string) => {
          Text(this.filterName(key))
            .fontSize(14)
            .fontColor(this.filter === key ? '#FFFFFF' : '#333333')
            .backgroundColor(this.filter === key ? '#4A90E2' : '#EEEEEE')
            .borderRadius(16)
            .padding({ left: 14, right: 14, top: 6, bottom: 6 })
            .margin({ right: 8 })
            .onClick(() => {
              this.filter = key;
              this.applyFilter();
            })
        }, (key: string) => key)
      }
      .padding({ left: 16, right: 16 })
    }
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .width('100%')
  }

  @Builder
  searchBar() {
    Row() {
      TextInput({ placeholder: '搜索歌曲 / 歌手 / 专辑（聚合多源）' })
        .layoutWeight(1)
        .height(40)
        .fontColor('#222222')
        .placeholderColor('#999999')
        .backgroundColor('#FFFFFF')
        .caretColor('#4A90E2')
        .onFocus(() => {
          if (this.searchHistory.length > 0) {
            this.showHistory = true;
          }
        })
        .onChange((value: string) => {
          this.keyword = value;
          if (this.showHistory) {
            this.showHistory = false;
          }
        })
      Button() {
        if (this.loading) {
          Row() {
            LoadingProgress()
              .width(16)
              .height(16)
              .color('#FFFFFF')
            Text('搜索中')
              .fontSize(14)
              .fontColor('#FFFFFF')
              .margin({ left: 6 })
          }
        } else {
          Text('搜索')
            .fontSize(14)
            .fontColor('#FFFFFF')
        }
      }
      .height(40)
      .margin({ left: 8 })
      .padding({ left: 14, right: 14 })
      .backgroundColor(this.loading ? '#8FB8E8' : '#4A90E2')
      .enabled(!this.loading)
      .onClick(() => {
        this.showHistory = false;
        this.doSearch();
      })
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 12 })
  }

  @Builder
  searchHistoryBar() {
    if (this.showHistory && this.searchHistory.length > 0) {
      Column() {
        Row() {
          Text('最近搜索')
            .fontSize(13)
            .fontColor('#666666')
          Blank()
          Text('清空')
            .fontSize(13)
            .fontColor('#4A90E2')
            .onClick(() => {
              this.clearSearchHistory();
            })
        }
        .width('100%')
        .margin({ bottom: 8 })

        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(this.searchHistory, (word: string) => {
            Text(word)
              .fontSize(13)
              .fontColor('#333333')
              .backgroundColor('#F0F0F0')
              .borderRadius(14)
              .padding({ left: 12, right: 12, top: 6, bottom: 6 })
              .margin({ right: 8, bottom: 8 })
              .onClick(() => {
                this.selectHistory(word);
              })
          }, (word: string) => word)
        }
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 8, bottom: 8 })
      .backgroundColor('#FFFFFF')
    }
  }

  @Builder
  listArea() {
    Column() {
      if (this.songs.length === 0) {
        if (this.recommendLoading) {
          Column() {
            Text('推荐加载中...')
              .fontSize(14)
              .fontColor('#999999')
          }
          .layoutWeight(1)
          .width('100%')
          .justifyContent(FlexAlign.Center)
        } else if (this.recommendSongs.length > 0) {
          Column() {
            Text('排行榜推荐')
              .fontSize(14)
              .fontWeight(FontWeight.Bold)
              .fontColor('#333333')
              .width('100%')
              .padding({ left: 16, top: 8, bottom: 4 })
            if (this.filteredRecommend().length === 0) {
              Column() {
                Text('当前音源暂无推荐，可切换到“全部”查看')
                  .fontSize(14)
                  .fontColor('#999999')
              }
              .layoutWeight(1)
              .width('100%')
              .justifyContent(FlexAlign.Center)
            } else {
              List() {
                ForEach(this.filteredRecommend(), (item: Song, idx: number) => {
                  ListItem() {
                    SongItem({
                      song: item,
                      isFavorite: this.isFavorite(item),
                      action: (song: Song) => {
                        this.playRecommend(idx);
                      },
                      download: (song: Song) => {
                        this.downloadSong(song);
                      },
                      favorite: (song: Song) => {
                        this.toggleFavorite(song);
                      }
                    })
                  }
                }, (item: Song) => 'reco@' + item.id + '@' + item.source)
              }
              .layoutWeight(1)
              .width('100%')
              .divider({ strokeWidth: 1, color: '#F0F0F0' })
            }
          }
          .layoutWeight(1)
          .width('100%')
        } else {
          Column() {
            Text('输入关键词开始搜索')
              .fontSize(14)
              .fontColor('#999999')
          }
          .layoutWeight(1)
          .width('100%')
          .justifyContent(FlexAlign.Center)
        }
      } else {
        List() {
          ForEach(this.songs, (item: Song) => {
            ListItem() {
              SongItem({
                song: item,
                isFavorite: this.isFavorite(item),
                action: (song: Song) => {
                  this.playSong(song);
                },
                download: (song: Song) => {
                  this.downloadSong(song);
                },
                favorite: (song: Song) => {
                  this.toggleFavorite(song);
                }
              })
            }
          }, (item: Song) => item.id + '@' + item.source)
        }
        .layoutWeight(1)
        .width('100%')
        .divider({ strokeWidth: 1, color: '#F0F0F0' })
      }
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  wideLayout() {
    Row() {
      Column() {
        this.headerBar()
        this.filterBar()
        this.searchBar()
        this.searchHistoryBar()
        this.listArea()
      }
      .layoutWeight(3)
      .height('100%')

      Column() {
        Row() {
          Text('播放')
            .fontSize(14)
            .fontColor(this.wideTab === 'now' ? '#4A90E2' : '#666666')
            .fontWeight(this.wideTab === 'now' ? FontWeight.Bold : FontWeight.Normal)
            .padding({ left: 16, right: 16, top: 8, bottom: 8 })
            .onClick(() => {
              this.wideTab = 'now';
            })
          Text('播放列表')
            .fontSize(14)
            .fontColor(this.wideTab === 'queue' ? '#4A90E2' : '#666666')
            .fontWeight(this.wideTab === 'queue' ? FontWeight.Bold : FontWeight.Normal)
            .padding({ left: 16, right: 16, top: 8, bottom: 8 })
            .onClick(() => {
              this.wideTab = 'queue';
            })
          Blank()
        }
        .width('100%')
        .padding({ left: 8, right: 8, top: 6 })

        if (this.wideTab === 'now') {
          NowPlaying({
            song: this.currentSong,
            isPlaying: this.isPlaying,
            positionMs: this.positionMs,
            durationMs: this.durationMs,
            volume: this.volume,
            lyrics: this.lyrics,
            currentLyricIndex: this.currentLyricIndex,
            compact: true,
            isFavorite: this.isFavorite(this.currentSong),
            onPrev: () => {
              this.prev();
            },
            onNext: () => {
              this.next();
            },
            onToggle: () => {
              this.toggle();
            },
            onSeek: (ms: number) => {
              this.seek(ms);
            },
            onVolume: (v: number) => {
              this.setVol(v);
            },
            onBack: () => {
            },
            onQueue: () => {
              this.wideTab = 'queue';
            },
            onFavorite: () => {
              this.toggleFavorite(this.currentSong);
            },
            onDownload: () => {
              if (this.currentSong.id !== '') {
                this.downloadSong(this.currentSong);
              }
            }
          })
            .layoutWeight(1)
        } else {
          PlaylistPanel({
            songs: this.favorites,
            currentIndex: this.favoriteIndex(),
            title: '播放列表',
            compact: true,
            onPick: (i: number) => {
              this.playFromQueue(this.favorites, i, false);
            },
            onClear: () => {
              this.clearFavorites();
            },
            onExport: () => {
              this.exportPlaylist();
            },
            onImport: () => {
              this.importPlaylist();
            },
            onImportSongs: () => {
              this.importSongs();
            },
            onBack: () => {
              this.wideTab = 'now';
            },
            onToggleSelect: (i: number) => {
              this.toggleSelect(i);
            },
            onToggleSelectAll: () => {
              this.toggleSelectAll();
            },
            onPlayAll: () => {
              this.playSelectedOrAll(false);
            },
            onRemove: (i: number) => {
              this.removeFavorite(i);
            }
          })
            .layoutWeight(1)
        }
      }
      .layoutWeight(2)
      .height('100%')
      .border({ width: { left: 1 }, color: '#EEEEEE' })
    }
    .layoutWeight(1)
    .width('100%')
  }

  @Builder
  narrowLayout() {
    if (this.page === 'now') {
      NowPlaying({
        song: this.currentSong,
        isPlaying: this.isPlaying,
        positionMs: this.positionMs,
        durationMs: this.durationMs,
        volume: this.volume,
        lyrics: this.lyrics,
        currentLyricIndex: this.currentLyricIndex,
        compact: false,
        isFavorite: this.isFavorite(this.currentSong),
        onPrev: () => {
          this.prev();
        },
        onNext: () => {
          this.next();
        },
        onToggle: () => {
          this.toggle();
        },
        onSeek: (ms: number) => {
          this.seek(ms);
        },
        onVolume: (v: number) => {
          this.setVol(v);
        },
        onBack: () => {
          this.page = 'home';
        },
        onQueue: () => {
          this.page = 'queue';
        },
        onFavorite: () => {
          this.toggleFavorite(this.currentSong);
        },
        onDownload: () => {
          if (this.currentSong.id !== '') {
            this.downloadSong(this.currentSong);
          }
        }
      })
    } else if (this.page === 'queue') {
      PlaylistPanel({
        songs: this.favorites,
        currentIndex: this.favoriteIndex(),
        title: '播放列表',
        compact: false,
        onPick: (i: number) => {
          this.playFromQueue(this.favorites, i, true);
          this.page = 'now';
        },
        onClear: () => {
          this.clearFavorites();
        },
        onExport: () => {
          this.exportPlaylist();
        },
        onImport: () => {
          this.importPlaylist();
        },
        onImportSongs: () => {
          this.importSongs();
        },
        onBack: () => {
          this.page = 'now';
        },
        onToggleSelect: (i: number) => {
          this.toggleSelect(i);
        },
        onToggleSelectAll: () => {
          this.toggleSelectAll();
        },
        onPlayAll: () => {
          this.playSelectedOrAll(true);
        },
        onRemove: (i: number) => {
          this.removeFavorite(i);
        }
      })
    } else {
      Column() {
        this.headerBar()
        this.filterBar()
        this.searchBar()
        this.searchHistoryBar()
        this.listArea()
        PlayerBar({
          currentSong: this.currentSong,
          isPlaying: this.isPlaying,
          positionMs: this.positionMs,
          durationMs: this.durationMs,
          volume: this.volume,
          showLyric: false,
          isFavorite: this.isFavorite(this.currentSong),
          onPrev: () => {
            this.prev();
          },
          onNext: () => {
            this.next();
          },
          onToggle: () => {
            this.toggle();
          },
          onSeek: (ms: number) => {
            this.seek(ms);
          },
          onVolume: (v: number) => {
            this.setVol(v);
          },
          onLyric: () => {
            this.openNow();
          },
          onOpen: () => {
            this.openNow();
          },
          favorite: () => {
            this.toggleFavorite(this.currentSong);
          }
        })
      }
      .width('100%')
      .height('100%')
    }
  }

  build() {
    Column() {
      if (this.isWide) {
        this.wideLayout()
      } else {
        Column() {
          this.narrowLayout()
        }
        .width('100%')
        .height('100%')
        .gesture(
          PanGesture({ direction: PanDirection.Horizontal })
            .onActionEnd((event: GestureEvent) => {
              this.onSwipeEnd(event.offsetX);
            })
        )
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F5F5F5')
    .onAreaChange((_old: Area, area: Area) => {
      const w: number = (typeof area.width === 'number') ? (area.width as number) : parseFloat(area.width as string);
      this.isWide = w >= 840;
    })
  }
}