import { TorrentInfo } from '../../model/TorrentInfo';

/**
 * Generic HarmonyOS IDataSource for LazyForEach with key-aware diffing.
 * When item identity keys and order are unchanged (typical 2-second poll),
 * underlying references update in-place without forcing full ListItem rebuilds.
 */
export class LazyListDataSource<T> implements IDataSource {
  private listeners: DataChangeListener[] = [];
  private items: T[] = [];
  private lastKeys: string[] = [];

  totalCount(): number {
    return this.items.length;
  }

  getData(index: number): T {
    return this.items[index];
  }

  getAll(): T[] {
    return this.items;
  }

  registerDataChangeListener(listener: DataChangeListener): void {
    if (this.listeners.indexOf(listener) < 0) {
      this.listeners.push(listener);
    }
  }

  unregisterDataChangeListener(listener: DataChangeListener): void {
    const pos: number = this.listeners.indexOf(listener);
    if (pos >= 0) {
      this.listeners.splice(pos, 1);
    }
  }

  /**
   * Replaces backing items. If keys match 1-to-1 in the same order,
   * skips onDataReloaded() so mounted ListItems preserve menus/swipe state
   * and update lightweight fields via O(1) lookup + tick.
   */
  replaceWithKeys(nextItems: T[], keyFn: (item: T) => string): boolean {
    const nextKeys: string[] = [];
    for (let i: number = 0; i < nextItems.length; i++) {
      nextKeys.push(keyFn(nextItems[i]));
    }

    let structureChanged: boolean = nextKeys.length !== this.lastKeys.length;
    if (!structureChanged) {
      for (let i: number = 0; i < nextKeys.length; i++) {
        if (nextKeys[i] !== this.lastKeys[i]) {
          structureChanged = true;
          break;
        }
      }
    }

    this.items = nextItems;
    this.lastKeys = nextKeys;

    if (structureChanged) {
      this.notifyDataReload();
    }
    return structureChanged;
  }

  clear(): void {
    if (this.items.length === 0) {
      return;
    }
    this.items = [];
    this.lastKeys = [];
    this.notifyDataReload();
  }

  private notifyDataReload(): void {
    for (let i: number = 0; i < this.listeners.length; i++) {
      this.listeners[i].onDataReloaded();
    }
  }
}

/**
 * O(1) non-proxied hash lookup cache for live TorrentInfo objects.
 * Eliminates O(N^2) linear scans inside mounted list cards during 2s polling.
 */
export class LiveTorrentIndex {
  private static byHash: Map<string, TorrentInfo> = new Map<string, TorrentInfo>();

  static rebuild(torrents: TorrentInfo[]): void {
    const next: Map<string, TorrentInfo> = new Map<string, TorrentInfo>();
    for (let i: number = 0; i < torrents.length; i++) {
      const item: TorrentInfo = torrents[i];
      if (item.hash.length > 0) {
        next.set(item.hash, item);
      }
    }
    LiveTorrentIndex.byHash = next;
  }

  static get(hash: string, fallback: TorrentInfo): TorrentInfo {
    if (hash.length > 0) {
      const found: TorrentInfo | undefined = LiveTorrentIndex.byHash.get(hash);
      if (found !== undefined) {
        return found;
      }
    }
    return fallback;
  }

  static find(hash: string): TorrentInfo | null {
    if (hash.length === 0) {
      return null;
    }
    const found: TorrentInfo | undefined = LiveTorrentIndex.byHash.get(hash);
    return found !== undefined ? found : null;
  }

  static size(): number {
    return LiveTorrentIndex.byHash.size;
  }
}
