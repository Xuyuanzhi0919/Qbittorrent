import { TorrentInfo } from '../../model/TorrentInfo';
import { MediaDisplayUnit, MediaKind, ParsedMediaMeta } from '../../model/MediaInfo';

export class MediaTitleParser {
  private static readonly NON_MEDIA_PATTERN: RegExp =
    /(?:\.(?:iso|dmg|exe|msi|apk|deb|rpm|img|bin|pkg|zip|tar\.gz|tgz|7z|rar)$|\b(?:ubuntu|debian|fedora|archlinux|centos|kali|windows[\s._-]?(?:10|11)|macos|linux[\s._-]?mint|proxmox|esxi|vmware|office[\s._-]?20\d\d|adobe|photoshop|matlab|autocad|live[\s._-]?cd|desktop[\s._-]?amd64|server[\s._-]?amd64)\b)/i;

  private static readonly HEX_HASH_PATTERN: RegExp = /^[0-9a-f]{32,64}$/i;
  private static readonly PARSE_CACHE: Map<string, ParsedMediaMeta> = new Map<string, ParsedMediaMeta>();
  private static readonly MAX_PARSE_CACHE: number = 512;

  static parse(rawName: string): ParsedMediaMeta {
    const raw: string = rawName.trim();
    if (raw.length === 0) {
      return new ParsedMediaMeta();
    }
    const cached: ParsedMediaMeta | undefined = MediaTitleParser.PARSE_CACHE.get(raw);
    if (cached !== undefined) {
      return cached;
    }
    const meta: ParsedMediaMeta = MediaTitleParser.parseUncached(raw);
    if (MediaTitleParser.PARSE_CACHE.size >= MediaTitleParser.MAX_PARSE_CACHE) {
      MediaTitleParser.PARSE_CACHE.clear();
    }
    MediaTitleParser.PARSE_CACHE.set(raw, meta);
    return meta;
  }

  private static parseUncached(raw: string): ParsedMediaMeta {
    const meta: ParsedMediaMeta = new ParsedMediaMeta();
    meta.rawName = raw;

    if (MediaTitleParser.HEX_HASH_PATTERN.test(raw) || MediaTitleParser.NON_MEDIA_PATTERN.test(raw)) {
      meta.cleanTitle = raw;
      meta.kind = 'other';
      meta.groupKey = `other_${raw.toLowerCase()}`;
      return meta;
    }

    // 1. Leading fansub / release group: [ANi] or 【喵萌奶茶屋】
    let hasFansubPrefix: boolean = false;
    const leadingGroup: RegExpMatchArray | null = raw.match(/^(?:\[([^\]]{1,24})\]|【([^】]{1,24})】)/);
    if (leadingGroup !== null) {
      const g: string = (leadingGroup[1] || leadingGroup[2] || '').trim();
      if (g.length > 0) {
        meta.releaseGroup = g;
        hasFansubPrefix = true;
      }
    }

    // Trailing scene release group: -FraMeSToR / -FLUX (ignore file extension first)
    const withoutExt: string = raw.replace(/\.(?:mkv|mp4|avi|ts|m2ts|mov|wmv|flv|rmvb|webm)$/i, '');
    if (meta.releaseGroup.length === 0) {
      const trailingGroup: RegExpMatchArray | null = withoutExt.match(/-([A-Za-z0-9]{2,18})$/);
      if (trailingGroup !== null) {
        const candidate: string = trailingGroup[1];
        if (!/^(?:dl|rip|hd|bit|fps|ch|aac|ac3|ddp|dts|hdr|x264|x265|hevc|avc|1080p|2160p|720p)$/i.test(candidate)) {
          meta.releaseGroup = candidate;
        }
      }
    }

    // 2. Resolution
    const resMatch: RegExpMatchArray | null = withoutExt.match(/(?:^|[\s._\-\[\(【])(2160p|4k|uhd|1080p|1080i|720p|1920x1080|3840x2160)(?=$|[\s._\-\]\)】])/i);
    if (resMatch !== null) {
      const r: string = resMatch[1].toUpperCase();
      if (r === '2160P' || r === '4K' || r === 'UHD' || r === '3840X2160') {
        meta.resolution = '4K';
      } else if (r === '1920X1080' || r === '1080I') {
        meta.resolution = '1080P';
      } else {
        meta.resolution = r;
      }
    }

    // 3. HDR / Dolby Vision
    const hdrMatch: RegExpMatchArray | null = withoutExt.match(/(?:^|[\s._\-\[\(【])(dolby[\s._-]?vision|dovi|dv|hdr10\+|hdr10plus|hdr10|hdr|hlg)(?=$|[\s._\-\]\)】])/i);
    if (hdrMatch !== null) {
      const h: string = hdrMatch[1].toUpperCase();
      if (h === 'DV' || h === 'DOVI' || h.includes('DOLBY')) {
        meta.hdrTag = 'DV';
      } else if (h.includes('10+') || h.includes('10PLUS')) {
        meta.hdrTag = 'HDR10+';
      } else {
        meta.hdrTag = 'HDR';
      }
    }

    // 4. Audio (prioritize Atmos > TrueHD > DTS-HD > DDP5.1)
    if (/(?:^|[\s._\-\[\(【])atmos(?=$|[\s._\-\]\)】])/i.test(withoutExt)) {
      meta.audioTag = 'Atmos';
    } else if (/(?:^|[\s._\-\[\(【])truehd(?=$|[\s._\-\]\)】])/i.test(withoutExt)) {
      meta.audioTag = 'TrueHD';
    } else if (/(?:^|[\s._\-\[\(【])(?:dts[\s._-]?hd[\s._-]?ma|dts[\s._-]?hd|dts[\s._-]?x)(?=$|[\s._\-\]\)】])/i.test(withoutExt)) {
      meta.audioTag = 'DTS-HD';
    } else if (/(?:^|[\s._\-\[\(【])(?:ddp5\.?1|eac3)(?=$|[\s._\-\]\)】])/i.test(withoutExt)) {
      meta.audioTag = 'DDP5.1';
    }

    // 5. Video Codec
    const codecMatch: RegExpMatchArray | null = withoutExt.match(/(?:^|[\s._\-\[\(【])(av1|hevc|x265|h\.?265|x264|h\.?264|avc)(?=$|[\s._\-\]\)】])/i);
    if (codecMatch !== null) {
      const c: string = codecMatch[1].toUpperCase();
      if (c === 'AV1') {
        meta.codecTag = 'AV1';
      } else if (c === 'HEVC' || c === 'X265' || c.includes('265')) {
        meta.codecTag = 'HEVC';
      } else {
        meta.codecTag = 'H.264';
      }
    }

    // 6. Subtitle / Language
    const subMatch: RegExpMatchArray | null = withoutExt.match(/(简日双语|繁日双语|简繁内封|简繁|简日|繁日|国语中字|中文字幕|中英双字|双语|简中|繁中|中字|(?:^|[\s._\-\[\(])(?:chs|cht|gb|big5)(?=$|[\s._\-\]\)]))/i);
    if (subMatch !== null) {
      const sRaw: string = subMatch[1].replace(/^[\s._\-\[\(]+/, '').trim();
      const sUp: string = sRaw.toUpperCase();
      if (sUp === 'CHS' || sUp === 'GB' || sRaw === '简中') {
        meta.subtitleTag = '简中';
      } else if (sUp === 'CHT' || sUp === 'BIG5' || sRaw === '繁中') {
        meta.subtitleTag = '繁中';
      } else if (sRaw === '中文字幕' || sRaw === '国语中字') {
        meta.subtitleTag = '中字';
      } else {
        meta.subtitleTag = sRaw;
      }
    }

    // 7. Season & Episode detection
    let cutIndex: number = withoutExt.length;

    // 7a. S01E05 / S01EP05 / S1E5
    const sxeMatch: RegExpMatchArray | null = withoutExt.match(/(?:^|[\s._\-\[\(])S(\d{1,2})[\s._\-]?E[P]?(\d{1,3})(?=$|[\s._\-\]\)vV])/i);
    if (sxeMatch !== null && sxeMatch.index !== undefined) {
      meta.season = parseInt(sxeMatch[1], 10);
      meta.episode = parseInt(sxeMatch[2], 10);
      cutIndex = Math.min(cutIndex, sxeMatch.index);
    }

    // 7b. Season pack: S01 / Season 2 / 第2季 / 第二季
    if (meta.season === 0) {
      const seasonPackMatch: RegExpMatchArray | null = withoutExt.match(/(?:^|[\s._\-\[\(])(?:S(\d{1,2})|Season[\s._-]?(\d{1,2}))(?=$|[\s._\-\]\)])/i);
      if (seasonPackMatch !== null && seasonPackMatch.index !== undefined) {
        const sNum: string = seasonPackMatch[1] || seasonPackMatch[2] || '0';
        meta.season = parseInt(sNum, 10);
        if (meta.episode === 0) {
          meta.isSeasonPack = true;
        }
        cutIndex = Math.min(cutIndex, seasonPackMatch.index);
      } else {
        const cnSeasonMatch: RegExpMatchArray | null = withoutExt.match(/第([0-9一二三四五六七八九十]{1,2})季/);
        if (cnSeasonMatch !== null && cnSeasonMatch.index !== undefined) {
          meta.season = MediaTitleParser.parseCnOrArabicNumber(cnSeasonMatch[1]);
          cutIndex = Math.min(cutIndex, cnSeasonMatch.index);
        }
      }
    }

    // 7c. Standalone episode: EP08 / E08 / 第08集 / 第08话 / " - 12 " / "[12]"
    if (meta.episode === 0) {
      const epMatch: RegExpMatchArray | null = withoutExt.match(/(?:^|[\s._\-\[\(])(?:EP?(\d{1,3})|第(\d{1,3})[集话話])(?=$|[\s._\-\]\)vV])/i);
      if (epMatch !== null && epMatch.index !== undefined) {
        const eNum: string = epMatch[1] || epMatch[2] || '0';
        meta.episode = parseInt(eNum, 10);
        meta.isSeasonPack = false;
        cutIndex = Math.min(cutIndex, epMatch.index);
      } else if (hasFansubPrefix) {
        // Anime fansub style: "[ANi] Title - 12 [1080P]" or "[Group] Title [08]"
        const dashEp: RegExpMatchArray | null = withoutExt.match(/\s-\s(\d{1,3})(?:v\d)?(?=\s*[\[\(【]|$)/i);
        if (dashEp !== null && dashEp.index !== undefined) {
          meta.episode = parseInt(dashEp[1], 10);
          cutIndex = Math.min(cutIndex, dashEp.index);
        } else {
          const bracketEp: RegExpMatchArray | null = withoutExt.match(/\[(\d{2,3})(?:v\d)?\]/);
          if (bracketEp !== null && bracketEp.index !== undefined) {
            meta.episode = parseInt(bracketEp[1], 10);
            cutIndex = Math.min(cutIndex, bracketEp.index);
          }
        }
      }
    }

    // Check full-season keywords
    if (/全\d{1,3}集|complete/i.test(withoutExt) && meta.episode === 0) {
      meta.isSeasonPack = true;
    }

    // 8. Year (1930 - 2039)
    const yearMatch: RegExpMatchArray | null = withoutExt.match(/(?:^|[\s._\-\(\[（])((?:19[3-9]\d|20[0-3]\d))(?=$|[\s._\-\)\]）])/);
    if (yearMatch !== null && yearMatch.index !== undefined) {
      const y: number = parseInt(yearMatch[1], 10);
      // Avoid treating a leading year title like "2012" or "1917" at index 0 as metadata cutoff
      if (yearMatch.index > 1) {
        meta.year = y;
        cutIndex = Math.min(cutIndex, yearMatch.index);
      }
    }

    // Also cut at first technical token if no year/episode cutoff found
    const techCut: RegExpMatchArray | null = withoutExt.match(/(?:^|[\s._\-\[\(【])(?:2160p|4k|1080p|720p|uhd|bluray|blu-ray|bdrip|remux|web-dl|webrip|hdtv|hevc|x265|x264|av1|hdr|atmos)(?=$|[\s._\-\]\)】])/i);
    if (techCut !== null && techCut.index !== undefined && techCut.index > 1) {
      cutIndex = Math.min(cutIndex, techCut.index);
    }

    // 9. Clean title extraction
    let titleSlice: string = withoutExt.substring(0, cutIndex);
    titleSlice = titleSlice.replace(/^(?:\[[^\]]{1,24}\]|【[^】]{1,24}】)\s*/, '');
    titleSlice = titleSlice.replace(/[\[\]【】()（）]/g, ' ');
    titleSlice = titleSlice.replace(/[._]/g, ' ');
    titleSlice = titleSlice.replace(/\s*[-–—]\s*$/, '');
    titleSlice = titleSlice.replace(/\s+/g, ' ').trim();
    meta.cleanTitle = titleSlice.length >= 2 ? titleSlice : withoutExt;

    // 10. Classify MediaKind
    const hasMediaSignal: boolean =
      meta.resolution.length > 0 ||
      meta.hdrTag.length > 0 ||
      meta.audioTag.length > 0 ||
      meta.codecTag.length > 0 ||
      meta.subtitleTag.length > 0 ||
      meta.year > 0 ||
      meta.season > 0 ||
      meta.episode > 0 ||
      meta.isSeasonPack ||
      hasFansubPrefix ||
      /\.(?:mkv|mp4|avi|ts|m2ts|mov)$/i.test(raw);

    if (!hasMediaSignal) {
      meta.kind = 'other';
    } else if (hasFansubPrefix || /简日|繁日|新番|国漫|Baha|ANi/i.test(raw)) {
      meta.kind = (meta.episode > 0 || meta.season > 0 || hasFansubPrefix) ? 'anime' : 'movie';
    } else if (meta.season > 0 || meta.episode > 0 || meta.isSeasonPack) {
      meta.kind = 'series';
    } else {
      meta.kind = 'movie';
    }

    // 11. Build normalized groupKey for series aggregation
    const normTitle: string = MediaTitleParser.normalizeKey(meta.cleanTitle);
    if (meta.kind === 'series' || meta.kind === 'anime') {
      const seasonPart: string = meta.season > 0 ? `_s${meta.season}` : '_s0';
      meta.groupKey = `${meta.kind}_${normTitle}${seasonPart}`;
    } else {
      meta.groupKey = `${meta.kind}_${normTitle}_${meta.year}`;
    }

    return meta;
  }

  static buildSearchCandidates(meta: ParsedMediaMeta): string[] {
    const result: string[] = [];
    const seen: Set<string> = new Set<string>();
    const addCandidate = (raw: string): void => {
      const cleaned: string = raw
        .replace(/^(?:第\s*[0-9一二三四五六七八九十]+\s*季)\s*/g, '')
        .replace(/\s*(?:第\s*[0-9一二三四五六七八九十]+\s*季|Season\s*\d+|S\d{1,2})\s*$/gi, '')
        .replace(/\s+/g, ' ')
        .trim();
      if (cleaned.length < 2) {
        return;
      }
      const key: string = cleaned.toLowerCase();
      if (!seen.has(key)) {
        seen.add(key);
        result.push(cleaned);
      }
    };

    const base: string = meta.cleanTitle.trim();
    if (base.length === 0) {
      return result;
    }

    // Split bilingual titles like "葬送的芙莉莲 / Sousou no Frieren" or "沙丘2 | Dune Part Two"
    const slashParts: string[] = base.split(/\s*[\/|｜]\s*/);
    if (slashParts.length > 1) {
      for (let i: number = 0; i < slashParts.length; i++) {
        addCandidate(slashParts[i]);
      }
    }

    addCandidate(base);

    // If mixed CJK + English without slash (e.g. "沙丘2 Dune Part Two"), extract CJK part and Latin part separately
    const cjkMatch: RegExpMatchArray | null = base.match(/[\u4e00-\u9fff\u3040-\u30ff][\u4e00-\u9fff\u3040-\u30ff0-9：:·\-\s]{1,}/);
    if (cjkMatch !== null) {
      addCandidate(cjkMatch[0]);
    }
    const latinMatch: RegExpMatchArray | null = base.match(/[A-Za-z][A-Za-z0-9'\-:\s]{2,}/);
    if (latinMatch !== null) {
      addCandidate(latinMatch[0]);
    }

    return result.slice(0, 4);
  }

  private static normalizeKey(text: string): string {
    return text.toLowerCase().replace(/[\s\-_.:：/\\'"!?！？,，·]+/g, '');
  }

  private static parseCnOrArabicNumber(token: string): number {
    const parsed: number = parseInt(token, 10);
    if (!Number.isNaN(parsed) && parsed > 0) {
      return parsed;
    }
    const map: Record<string, number> = {
      '一': 1, '二': 2, '三': 3, '四': 4, '五': 5,
      '六': 6, '七': 7, '八': 8, '九': 9, '十': 10
    };
    return map[token] !== undefined ? map[token] : 1;
  }
}

export class MediaGroupAggregator {
  static groupTorrents(torrents: TorrentInfo[]): MediaDisplayUnit[] {
    const parsedList: ParsedMediaMeta[] = [];
    const groupCounts: Map<string, number> = new Map<string, number>();

    for (let i: number = 0; i < torrents.length; i++) {
      const meta: ParsedMediaMeta = MediaTitleParser.parse(torrents[i].name);
      parsedList.push(meta);
      if (meta.kind === 'series' || meta.kind === 'anime') {
        const prev: number = groupCounts.get(meta.groupKey) || 0;
        groupCounts.set(meta.groupKey, prev + 1);
      }
    }

    const units: MediaDisplayUnit[] = [];
    const seriesUnitMap: Map<string, MediaDisplayUnit> = new Map<string, MediaDisplayUnit>();

    for (let i: number = 0; i < torrents.length; i++) {
      const torrent: TorrentInfo = torrents[i];
      const meta: ParsedMediaMeta = parsedList[i];
      const count: number = groupCounts.get(meta.groupKey) || 0;

      if ((meta.kind === 'series' || meta.kind === 'anime') && count >= 2) {
        let unit: MediaDisplayUnit | undefined = seriesUnitMap.get(meta.groupKey);
        if (!unit) {
          unit = new MediaDisplayUnit();
          unit.unitKey = `group_${meta.groupKey}`;
          unit.isSeriesGroup = true;
          unit.primaryMeta = meta;
          seriesUnitMap.set(meta.groupKey, unit);
          units.push(unit);
        }
        unit.torrents.push(torrent);
      } else {
        const unit: MediaDisplayUnit = new MediaDisplayUnit();
        unit.unitKey = `single_${torrent.hash}`;
        unit.isSeriesGroup = false;
        unit.primaryMeta = meta;
        unit.torrents = [torrent];
        MediaGroupAggregator.computeUnitStats(unit);
        units.push(unit);
      }
    }

    // Sort episodes ascending inside each series group and compute aggregated stats
    seriesUnitMap.forEach((unit: MediaDisplayUnit) => {
      unit.torrents.sort((a: TorrentInfo, b: TorrentInfo) => {
        const ma: ParsedMediaMeta = MediaTitleParser.parse(a.name);
        const mb: ParsedMediaMeta = MediaTitleParser.parse(b.name);
        if (ma.season !== mb.season) {
          return ma.season - mb.season;
        }
        if (ma.episode !== mb.episode) {
          return ma.episode - mb.episode;
        }
        return a.name.localeCompare(b.name);
      });
      MediaGroupAggregator.computeUnitStats(unit);
    });

    return units;
  }

  private static computeUnitStats(unit: MediaDisplayUnit): void {
    let totalSize: number = 0;
    let completedCount: number = 0;
    let progressSum: number = 0;
    let totalDl: number = 0;
    let totalUp: number = 0;
    let hasActive: boolean = false;
    let pausedCount: number = 0;

    for (let i: number = 0; i < unit.torrents.length; i++) {
      const t: TorrentInfo = unit.torrents[i];
      totalSize += t.size;
      if (t.isCompleted() || t.progress >= 1) {
        completedCount += 1;
      }
      progressSum += t.progress;
      totalDl += t.dlspeed;
      totalUp += t.upspeed;
      if (t.isActive()) {
        hasActive = true;
      }
      if (t.isPaused()) {
        pausedCount += 1;
      }
    }

    unit.totalSize = totalSize;
    unit.completedCount = completedCount;
    unit.avgProgress = unit.torrents.length > 0 ? progressSum / unit.torrents.length : 0;
    unit.totalDlSpeed = totalDl;
    unit.totalUpSpeed = totalUp;
    unit.hasActive = hasActive;
    unit.allPaused = unit.torrents.length > 0 && pausedCount === unit.torrents.length;
  }
}
