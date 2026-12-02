import Dexie, { type Table } from 'dexie'
import {
  Track, Playlist, EqPreset, UserSettings, PlayEvent
} from '../types/music'

export class AuraBeatDatabase extends Dexie {
  tracks!: Table<Track, string>
  playlists!: Table<Playlist, string>
  eqPresets!: Table<EqPreset, string>
  settings!: Table<UserSettings, string>
  playEvents!: Table<PlayEvent, string>
  recentSearches!: Table<{ id: string; query: string; timestamp: string }, string>

  constructor() {
    super('AuraBeatDB')
    this.version(1).stores({
      tracks: 'id, title, artist, album, genre, year, dateAdded, playCount, isFavorite, filePath, fileName, isDemo',
      playlists: 'id, name, createdAt, isSmart',
      eqPresets: 'id, name, isBuiltIn',
      settings: 'id',
      playEvents: 'id, trackId, timestamp',
      recentSearches: 'id, timestamp',
    })
  }
}

export const db = new AuraBeatDatabase()

export const DEFAULT_USER_SETTINGS: UserSettings = {
  id: 'music-settings',
  theme: 'dark',
  accentColor: '#19E6C8',
  nowPlayingBackground: 'gradient',
  albumArtShape: 'rounded',
  phoneFrame: false,
  activeTabs: ['folders'],
  minTrackLengthSeconds: 0,
  crossfadeSeconds: 0,
  gapless: true,
  skipSilence: false,
  resumeOnStart: true,
  soundEffectsEnabled: false,
  bassBoost: 0,
  virtualizer: 0,
  reverbPreset: 'none',
  loudnessNorm: false,
  preamp: 0,
  balance: 0,
  mono: false,
  playbackSpeed: 1.0,
  mediaSessionEnabled: true,
}

export async function initializeDatabase(): Promise<void> {
  const settingsCount = await db.settings.count()
  if (settingsCount === 0) {
    await db.settings.put(DEFAULT_USER_SETTINGS)
  }

  // Remove any legacy demo tracks so Music starts completely empty until user picks a folder
  try {
    const allTracks = await db.tracks.toArray()
    const demoIds = allTracks.filter(t => t.isDemo).map(t => t.id)
    if (demoIds.length > 0) {
      await db.tracks.bulkDelete(demoIds)
    }
  } catch (err) {
    console.warn('[Music] Cleanup warning:', err)
  }
}

export async function recordPlayEvent(trackId: string, durationPlayed: number): Promise<void> {
  const track = await db.tracks.get(trackId)
  if (!track) return

  const now = new Date().toISOString()
  await db.transaction('rw', db.tracks, db.playEvents, async () => {
    await db.tracks.update(trackId, {
      playCount: (track.playCount || 0) + 1,
      lastPlayed: now,
    })

    await db.playEvents.add({
      id: `play-${Date.now()}-${Math.random().toString(36).substring(2, 7)}`,
      trackId,
      timestamp: now,
      durationPlayed,
    })
  })
}
