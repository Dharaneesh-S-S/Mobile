import React, { useState, useEffect, useRef, useMemo, useCallback } from 'react'
import { useLiveQuery } from 'dexie-react-hooks'
import {
  FolderOpen,
  Search,
  Heart,
  Play,
  Pause,
  SkipBack,
  SkipForward,
  Shuffle,
  ListOrdered,
  Music2,
  X,
  Loader2,
  FolderSync,
} from 'lucide-react'
import { db, initializeDatabase, recordPlayEvent } from './db'
import { parseAudioFile } from './db/id3Parser'
import { audioEngine } from './audio/AudioEngine'
import { updateMediaSession, updateMediaSessionPosition } from './audio/mediaSession'
import { Track } from './types/music'
import { formatDuration } from './utils/formatters'

const FOLDER_STORAGE_KEY = 'aurabeat_selected_folder_name'
const ORDER_STORAGE_KEY = 'aurabeat_playback_order'
const SUPPORTED_EXTS = ['.mp3', '.m4a', '.aac', '.flac', '.wav', '.ogg', '.opus']

type PlaybackOrder = 'order' | 'mixed'

function shuffleIds(ids: string[], avoidFirstId?: string): string[] {
  const arr = [...ids]
  for (let i = arr.length - 1; i > 0; i--) {
    const j = Math.floor(Math.random() * (i + 1))
    ;[arr[i], arr[j]] = [arr[j], arr[i]]
  }
  if (avoidFirstId && arr.length > 1 && arr[0] === avoidFirstId) {
    const swapIdx = 1 + Math.floor(Math.random() * (arr.length - 1))
    ;[arr[0], arr[swapIdx]] = [arr[swapIdx], arr[0]]
  }
  return arr
}

export function App() {
  const tracks = useLiveQuery(() => db.tracks.toArray(), []) || []

  const [selectedFolderName, setSelectedFolderName] = useState<string | null>(() => {
    return localStorage.getItem(FOLDER_STORAGE_KEY)
  })
  const [playbackOrder, setPlaybackOrder] = useState<PlaybackOrder>(() => {
    return localStorage.getItem(ORDER_STORAGE_KEY) === 'mixed' ? 'mixed' : 'order'
  })

  const [searchQuery, setSearchQuery] = useState('')
  const [filterMode, setFilterMode] = useState<'all' | 'favorites'>('all')
  const [isImporting, setIsImporting] = useState(false)
  const [importStatus, setImportStatus] = useState('')

  const [currentTrack, setCurrentTrack] = useState<Track | null>(null)
  const [isPlaying, setIsPlaying] = useState(false)
  const [currentTime, setCurrentTime] = useState(0)
  const [duration, setDuration] = useState(0)

  const folderInputRef = useRef<HTMLInputElement>(null)
  const filesInputRef = useRef<HTMLInputElement>(null)
  const tracksRef = useRef<Track[]>(tracks)
  const currentTrackRef = useRef<Track | null>(currentTrack)
  const orderRef = useRef<PlaybackOrder>(playbackOrder)

  // Mixed-order cycle tracking: every song plays once before any repeats
  const shuffledDeckRef = useRef<string[]>([])
  const playedInCycleRef = useRef<Set<string>>(new Set())
  const playHistoryRef = useRef<string[]>([])

  tracksRef.current = tracks
  currentTrackRef.current = currentTrack
  orderRef.current = playbackOrder

  useEffect(() => {
    document.documentElement.classList.add('dark')
    initializeDatabase().catch(console.error)
  }, [])

  // Keep shuffled deck synced with current folder tracks
  useEffect(() => {
    const ids = tracks.map(t => t.id)
    if (ids.length === 0) {
      shuffledDeckRef.current = []
      playedInCycleRef.current.clear()
      return
    }
    const idSet = new Set(ids)
    const existingValid = shuffledDeckRef.current.filter(id => idSet.has(id))
    if (existingValid.length !== ids.length) {
      shuffledDeckRef.current = shuffleIds(ids, currentTrackRef.current?.id)
      playedInCycleRef.current.clear()
      if (currentTrackRef.current && idSet.has(currentTrackRef.current.id)) {
        playedInCycleRef.current.add(currentTrackRef.current.id)
      }
    }
  }, [tracks])

  const playTrackItem = useCallback(async (track: Track, recordHistory = true) => {
    if (recordHistory && currentTrackRef.current && currentTrackRef.current.id !== track.id) {
      playHistoryRef.current = [...playHistoryRef.current.slice(-99), currentTrackRef.current.id]
    }
    playedInCycleRef.current.add(track.id)
    setCurrentTrack(track)
    setCurrentTime(0)
    setDuration(track.duration || 0)
    await audioEngine.playTrack(track, 0, 0)
  }, [])

  const playNextTrack = useCallback(() => {
    const allTracks = tracksRef.current
    if (allTracks.length === 0) return

    const cur = currentTrackRef.current
    if (orderRef.current === 'order') {
      const curIdx = cur ? allTracks.findIndex(t => t.id === cur.id) : -1
      const nextIdx = curIdx >= 0 ? (curIdx + 1) % allTracks.length : 0
      playTrackItem(allTracks[nextIdx])
      return
    }

    // Mixed Order: play every song in the folder once before repeating
    const trackMap = new Map(allTracks.map(t => [t.id, t]))
    let nextId = shuffledDeckRef.current.find(
      id => trackMap.has(id) && !playedInCycleRef.current.has(id)
    )

    if (!nextId) {
      // Every song in the folder has been played -> start a fresh cycle
      playedInCycleRef.current.clear()
      shuffledDeckRef.current = shuffleIds(
        allTracks.map(t => t.id),
        cur?.id
      )
      nextId = shuffledDeckRef.current[0]
    }

    const nextTrack = nextId ? trackMap.get(nextId) : allTracks[0]
    if (nextTrack) {
      playTrackItem(nextTrack)
    }
  }, [playTrackItem])

  const playPrevTrack = useCallback(() => {
    if (audioEngine.audio.currentTime > 3) {
      audioEngine.seek(0)
      setCurrentTime(0)
      return
    }

    const allTracks = tracksRef.current
    if (allTracks.length === 0) return

    if (orderRef.current === 'mixed' && playHistoryRef.current.length > 0) {
      const prevId = playHistoryRef.current.pop()
      const prevTrack = allTracks.find(t => t.id === prevId)
      if (prevTrack) {
        playTrackItem(prevTrack, false)
        return
      }
    }

    const cur = currentTrackRef.current
    const curIdx = cur ? allTracks.findIndex(t => t.id === cur.id) : 0
    const prevIdx = curIdx > 0 ? curIdx - 1 : allTracks.length - 1
    playTrackItem(allTracks[prevIdx], false)
  }, [playTrackItem])

  // Wire AudioEngine events
  useEffect(() => {
    audioEngine.onTimeUpdate = (cur, dur) => {
      setCurrentTime(cur)
      setDuration(dur || currentTrackRef.current?.duration || 0)
      updateMediaSessionPosition(cur, dur || 0, 1)
    }
    audioEngine.onStateChange = (playing) => {
      setIsPlaying(playing)
    }
    audioEngine.onPlayCountThresholdReached = (track) => {
      recordPlayEvent(track.id, Math.round(audioEngine.audio.currentTime)).catch(() => {})
    }
    audioEngine.onTrackEnd = () => {
      playNextTrack()
    }
  }, [playNextTrack])

  // Update lockscreen / browser media session
  useEffect(() => {
    updateMediaSession(currentTrack, isPlaying, {
      onPlay: () => audioEngine.resume(),
      onPause: () => audioEngine.pause(),
      onPrev: () => playPrevTrack(),
      onNext: () => playNextTrack(),
      onSeek: (offset) => audioEngine.seekRelative(offset),
      onStop: () => {
        audioEngine.pause()
        setIsPlaying(false)
      },
    })
  }, [currentTrack, isPlaying, playPrevTrack, playNextTrack])

  // Process chosen folder files, store in IndexedDB, and immediately start playing
  const importFolderFiles = async (
    entries: { file: File; relativePath: string }[],
    folderLabel: string
  ) => {
    if (entries.length === 0) {
      setIsImporting(false)
      setImportStatus('No supported audio files found in that folder.')
      return
    }

    setIsImporting(true)
    setImportStatus(`Loading 0 / ${entries.length} songs...`)

    try {
      // Preserve favorite status by filePath/fileName if user re-picks same songs
      const existing = await db.tracks.toArray()
      const favKeys = new Set(
        existing.filter(t => t.isFavorite).map(t => t.filePath || t.fileName)
      )

      const parsedTracks: Track[] = []
      for (let i = 0; i < entries.length; i++) {
        const { file, relativePath } = entries[i]
        setImportStatus(`Loading ${i + 1} / ${entries.length}: ${file.name}`)
        try {
          const parsed = await parseAudioFile(file, relativePath)
          if (favKeys.has(parsed.filePath) || favKeys.has(parsed.fileName)) {
            parsed.isFavorite = true
          }
          parsedTracks.push(parsed)
        } catch (err) {
          console.warn('Skipped audio file:', file.name, err)
        }
      }

      if (parsedTracks.length === 0) {
        setIsImporting(false)
        setImportStatus('No readable audio files found in that folder.')
        return
      }

      // Sort tracks naturally by filename / title
      parsedTracks.sort((a, b) =>
        (a.fileName || a.title).localeCompare(b.fileName || b.title, undefined, {
          numeric: true,
          sensitivity: 'base',
        })
      )

      await db.tracks.clear()
      await db.tracks.bulkPut(parsedTracks)

      localStorage.setItem(FOLDER_STORAGE_KEY, folderLabel)
      setSelectedFolderName(folderLabel)
      setSearchQuery('')
      setFilterMode('all')

      // Reset cycle & auto-start playing immediately
      playHistoryRef.current = []
      playedInCycleRef.current.clear()
      shuffledDeckRef.current = shuffleIds(parsedTracks.map(t => t.id))

      const firstTrack =
        orderRef.current === 'mixed'
          ? parsedTracks.find(t => t.id === shuffledDeckRef.current[0]) || parsedTracks[0]
          : parsedTracks[0]

      await playTrackItem(firstTrack, false)
    } finally {
      setIsImporting(false)
      setImportStatus('')
    }
  }

  const readDirectoryEntries = async (
    dirHandle: FileSystemDirectoryHandle,
    path: string = ''
  ): Promise<{ file: File; relativePath: string }[]> => {
    const results: { file: File; relativePath: string }[] = []
    // @ts-ignore
    for await (const entry of dirHandle.values()) {
      if (entry.kind === 'file') {
        const file = await entry.getFile()
        const lower = file.name.toLowerCase()
        if (SUPPORTED_EXTS.some(ext => lower.endsWith(ext))) {
          results.push({ file, relativePath: path ? `${path}/${file.name}` : file.name })
        }
      } else if (entry.kind === 'directory') {
        const sub = await readDirectoryEntries(
          entry as FileSystemDirectoryHandle,
          path ? `${path}/${entry.name}` : entry.name
        )
        results.push(...sub)
      }
    }
    return results
  }

  const handleSelectFolder = () => {
    setImportStatus('')
    const isMobile =
      typeof navigator !== 'undefined' &&
      /Android|iPhone|iPad|iPod/i.test(navigator.userAgent)

    // Android Chrome / Android WebView do NOT support webkitdirectory or showDirectoryPicker.
    // Trigger the standard multi-file audio picker directly so the user can pick songs from any folder.
    if (isMobile) {
      filesInputRef.current?.click()
      return
    }

    const isInIframe = typeof window !== 'undefined' && window.self !== window.top
    if (!isInIframe && 'showDirectoryPicker' in window) {
      // Only use showDirectoryPicker in top-level desktop window; inside an iframe it throws SecurityError
      // and consumes the user activation gesture before fallback click() can run.
      ;(async () => {
        try {
          // @ts-ignore
          const dirHandle: FileSystemDirectoryHandle = await window.showDirectoryPicker({
            id: 'music-folder-picker',
            mode: 'read',
          })
          setIsImporting(true)
          setImportStatus('Scanning folder...')
          const entries = await readDirectoryEntries(dirHandle, dirHandle.name)
          if (entries.length === 0) {
            setIsImporting(false)
            setImportStatus('No supported audio files found in that folder.')
            return
          }
          await importFolderFiles(entries, dirHandle.name)
        } catch (err: any) {
          setIsImporting(false)
          if (err?.name !== 'AbortError') {
            setImportStatus('Could not open folder picker. Try selecting audio files below.')
          }
        }
      })()
      return
    }

    // Synchronous click preserves browser user gesture inside desktop iframe
    folderInputRef.current?.click()
  }

  const handleFolderInputChange = async (e: React.ChangeEvent<HTMLInputElement>) => {
    const files = e.target.files
    if (!files || files.length === 0) return

    const entries: { file: File; relativePath: string }[] = []
    let detectedFolder = 'Music Folder'

    for (let i = 0; i < files.length; i++) {
      const f = files[i]
      if (i === 0 && f.webkitRelativePath) {
        const top = f.webkitRelativePath.split('/')[0]
        if (top) detectedFolder = top
      }
      const lower = f.name.toLowerCase()
      if (SUPPORTED_EXTS.some(ext => lower.endsWith(ext))) {
        entries.push({ file: f, relativePath: f.webkitRelativePath || f.name })
      }
    }

    e.target.value = ''
    if (entries.length === 0) {
      setImportStatus('No supported audio files (.mp3, .m4a, .aac, .flac, .wav, .ogg, .opus) found.')
      return
    }
    await importFolderFiles(entries, detectedFolder)
  }

  const togglePlaybackOrder = () => {
    const next: PlaybackOrder = playbackOrder === 'order' ? 'mixed' : 'order'
    setPlaybackOrder(next)
    localStorage.setItem(ORDER_STORAGE_KEY, next)

    if (next === 'mixed' && tracks.length > 0) {
      playedInCycleRef.current.clear()
      shuffledDeckRef.current = shuffleIds(
        tracks.map(t => t.id),
        currentTrack?.id
      )
      if (currentTrack) {
        playedInCycleRef.current.add(currentTrack.id)
      }
    }
  }

  const toggleFavorite = async (track: Track, e?: React.MouseEvent) => {
    if (e) e.stopPropagation()
    const nextFav = !track.isFavorite
    await db.tracks.update(track.id, { isFavorite: nextFav })
    if (currentTrack?.id === track.id) {
      setCurrentTrack({ ...track, isFavorite: nextFav })
    }
  }

  const togglePlayPause = () => {
    if (!currentTrack) {
      if (tracks.length > 0) {
        const first =
          playbackOrder === 'mixed'
            ? tracks.find(t => t.id === shuffledDeckRef.current[0]) || tracks[0]
            : tracks[0]
        playTrackItem(first)
      }
      return
    }
    audioEngine.togglePlayPause()
  }

  const handleSeekChange = (e: React.ChangeEvent<HTMLInputElement>) => {
    const targetSec = Number(e.target.value)
    setCurrentTime(targetSec)
    audioEngine.seek(targetSec)
  }

  const favoritesCount = useMemo(() => tracks.filter(t => t.isFavorite).length, [tracks])

  const visibleTracks = useMemo(() => {
    const q = searchQuery.trim().toLowerCase()
    return tracks.filter(t => {
      if (filterMode === 'favorites' && !t.isFavorite) return false
      if (!q) return true
      return (
        t.title.toLowerCase().includes(q) ||
        t.artist.toLowerCase().includes(q) ||
        t.fileName.toLowerCase().includes(q)
      )
    })
  }, [tracks, searchQuery, filterMode])

  const liveCurrentTrack = useMemo(() => {
    if (!currentTrack) return null
    return tracks.find(t => t.id === currentTrack.id) || currentTrack
  }, [currentTrack, tracks])

  const hasFolder = Boolean(selectedFolderName) && tracks.length > 0

  return (
    <div className="h-screen w-screen flex flex-col bg-[#030707] text-[#F4FFFD] select-none overflow-hidden font-sans">
      {/* Visually hidden inputs (sr-only instead of display:none so Android WebView allows file chooser) */}
      <input
        ref={folderInputRef}
        type="file"
        // @ts-ignore
        webkitdirectory=""
        directory=""
        multiple
        onChange={handleFolderInputChange}
        className="sr-only"
      />
      <input
        ref={filesInputRef}
        type="file"
        multiple
        accept="audio/*,.mp3,.m4a,.aac,.flac,.wav,.ogg,.opus"
        onChange={handleFolderInputChange}
        className="sr-only"
      />

      {!hasFolder ? (
        /* EMPTY STATE: Ask user to select a folder from local storage */
        <div className="flex-1 flex items-center justify-center p-6">
          <div className="w-full max-w-md rounded-3xl bg-[#051211]/95 border border-teal-500/25 p-8 text-center shadow-[0_20px_50px_rgba(0,0,0,0.7)]">
            <div className="w-16 h-16 mx-auto mb-5 rounded-2xl bg-[#19E6C8]/15 border border-[#19E6C8]/40 flex items-center justify-center text-[#19E6C8] shadow-[0_0_25px_rgba(25,230,200,0.2)]">
              {isImporting ? (
                <Loader2 className="w-8 h-8 animate-spin" />
              ) : (
                <FolderOpen className="w-8 h-8" />
              )}
            </div>

            <h1 className="text-xl font-extrabold text-white tracking-tight">
              Select Music Folder
            </h1>
            <p className="text-xs text-[#94B5B0] mt-2 leading-relaxed">
              Choose a folder from your local storage. Your songs will load and start playing automatically, and this folder stays saved until you choose a different one.
            </p>

            {importStatus && (
              <p className="mt-4 text-xs font-semibold text-[#19E6C8] truncate">
                {importStatus}
              </p>
            )}

            <button
              type="button"
              disabled={isImporting}
              onClick={handleSelectFolder}
              className="mt-6 w-full py-3.5 px-5 rounded-full bg-[#19E6C8] hover:bg-[#2DD4BF] text-[#030707] font-extrabold text-sm shadow-[0_0_24px_rgba(25,230,200,0.35)] transition active:scale-95 disabled:opacity-60 flex items-center justify-center gap-2 cursor-pointer"
            >
              <FolderOpen className="w-4 h-4 stroke-[2.5]" />
              <span>{isImporting ? 'Loading Songs...' : 'Choose Folder'}</span>
            </button>

            <button
              type="button"
              disabled={isImporting}
              onClick={() => {
                setImportStatus('')
                filesInputRef.current?.click()
              }}
              className="mt-2.5 w-full py-2.5 px-4 rounded-full bg-[#081A18] hover:bg-teal-500/15 border border-teal-500/25 text-[#94B5B0] hover:text-[#19E6C8] font-semibold text-xs transition active:scale-95 disabled:opacity-60 cursor-pointer"
            >
              Or Select Audio Files Directly
            </button>
          </div>
        </div>
      ) : (
        /* FOLDER PLAYER VIEW */
        <>
          {/* Top Bar: Folder info + Change Folder + Search + Filter & Order */}
          <header className="shrink-0 bg-[#051211]/95 border-b border-teal-500/20 px-4 pt-3.5 pb-3 space-y-3">
            <div className="flex items-center justify-between gap-3">
              <div className="flex items-center gap-2.5 min-w-0">
                <div className="w-9 h-9 rounded-xl bg-[#19E6C8]/15 border border-[#19E6C8]/30 flex items-center justify-center text-[#19E6C8] shrink-0">
                  <Music2 className="w-4 h-4" />
                </div>
                <div className="min-w-0">
                  <h1 className="text-sm font-extrabold text-white truncate">
                    {selectedFolderName}
                  </h1>
                  <p className="text-[11px] text-[#94B5B0]">
                    {tracks.length} {tracks.length === 1 ? 'song' : 'songs'}
                    {isImporting && importStatus ? ` · ${importStatus}` : ''}
                  </p>
                </div>
              </div>

              <button
                type="button"
                disabled={isImporting}
                onClick={handleSelectFolder}
                className="shrink-0 flex items-center gap-1.5 px-3 py-1.5 rounded-full bg-[#081A18] hover:bg-teal-500/15 border border-teal-500/30 text-xs font-bold text-[#19E6C8] transition active:scale-95"
              >
                {isImporting ? (
                  <Loader2 className="w-3.5 h-3.5 animate-spin" />
                ) : (
                  <FolderSync className="w-3.5 h-3.5" />
                )}
                <span>Change Folder</span>
              </button>
            </div>

            {/* Search inside folder */}
            <div className="relative flex items-center bg-[#081A18] border border-teal-500/20 focus-within:border-[#19E6C8] rounded-full px-3.5 py-2 transition">
              <Search className="w-4 h-4 text-teal-400/60 shrink-0 mr-2" />
              <input
                type="text"
                value={searchQuery}
                onChange={(e) => setSearchQuery(e.target.value)}
                placeholder="Search songs in this folder..."
                className="w-full bg-transparent text-xs text-white placeholder:text-teal-400/50 focus:outline-none"
              />
              {searchQuery && (
                <button
                  type="button"
                  onClick={() => setSearchQuery('')}
                  className="p-0.5 text-teal-400/70 hover:text-white"
                >
                  <X className="w-3.5 h-3.5" />
                </button>
              )}
            </div>

            {/* Filter (All / Favorites) + Playback Order (In Order / Mixed Order) */}
            <div className="flex items-center justify-between gap-2">
              <div className="flex items-center gap-1.5">
                <button
                  type="button"
                  onClick={() => setFilterMode('all')}
                  className={`px-3 py-1 rounded-full text-xs font-bold transition ${
                    filterMode === 'all'
                      ? 'bg-[#19E6C8] text-[#030707]'
                      : 'bg-[#081A18] text-[#94B5B0] border border-teal-500/20 hover:text-white'
                  }`}
                >
                  All ({tracks.length})
                </button>
                <button
                  type="button"
                  onClick={() => setFilterMode('favorites')}
                  className={`flex items-center gap-1 px-3 py-1 rounded-full text-xs font-bold transition ${
                    filterMode === 'favorites'
                      ? 'bg-[#19E6C8] text-[#030707]'
                      : 'bg-[#081A18] text-[#94B5B0] border border-teal-500/20 hover:text-white'
                  }`}
                >
                  <Heart
                    className={`w-3 h-3 ${
                      filterMode === 'favorites' ? 'fill-[#030707]' : 'text-rose-400'
                    }`}
                  />
                  <span>Favorites ({favoritesCount})</span>
                </button>
              </div>

              <button
                type="button"
                onClick={togglePlaybackOrder}
                className={`flex items-center gap-1.5 px-3 py-1 rounded-full text-xs font-bold border transition active:scale-95 ${
                  playbackOrder === 'mixed'
                    ? 'bg-teal-500/20 text-[#19E6C8] border-[#19E6C8]/50'
                    : 'bg-[#081A18] text-[#94B5B0] border-teal-500/20 hover:text-white'
                }`}
                title={
                  playbackOrder === 'mixed'
                    ? 'Mixed Order: plays every song once before repeating'
                    : 'In Order: plays songs sequentially'
                }
              >
                {playbackOrder === 'mixed' ? (
                  <>
                    <Shuffle className="w-3.5 h-3.5" />
                    <span>Mixed</span>
                  </>
                ) : (
                  <>
                    <ListOrdered className="w-3.5 h-3.5" />
                    <span>In Order</span>
                  </>
                )}
              </button>
            </div>
          </header>

          {/* Scrollable Song List */}
          <main className="flex-1 overflow-y-auto px-3 py-3 space-y-1.5">
            {visibleTracks.length === 0 ? (
              <div className="h-full flex flex-col items-center justify-center text-center py-16 px-4 text-[#94B5B0] text-xs">
                <Music2 className="w-8 h-8 text-teal-500/40 mb-2" />
                <p>
                  {filterMode === 'favorites'
                    ? 'No favorite songs yet. Tap the heart icon on any song.'
                    : 'No songs match your search in this folder.'}
                </p>
              </div>
            ) : (
              visibleTracks.map((track, idx) => {
                const isActive = liveCurrentTrack?.id === track.id
                return (
                  <div
                    key={track.id}
                    onClick={() => playTrackItem(track)}
                    className={`flex items-center gap-3 px-3 py-2.5 rounded-2xl cursor-pointer transition border ${
                      isActive
                        ? 'bg-[#081A18] border-[#19E6C8]/60 shadow-[0_0_16px_rgba(25,230,200,0.12)]'
                        : 'bg-[#051211]/70 hover:bg-[#081A18]/80 border-teal-500/10'
                    }`}
                  >
                    <div
                      className={`w-8 h-8 rounded-xl flex items-center justify-center text-xs font-bold shrink-0 ${
                        isActive
                          ? 'bg-[#19E6C8] text-[#030707]'
                          : 'bg-[#081A18] text-teal-400/70'
                      }`}
                    >
                      {isActive && isPlaying ? (
                        <Pause className="w-3.5 h-3.5 fill-current" />
                      ) : (
                        <span>{idx + 1}</span>
                      )}
                    </div>

                    <div className="flex-1 min-w-0">
                      <div
                        className={`text-sm font-bold truncate ${
                          isActive ? 'text-[#19E6C8]' : 'text-white'
                        }`}
                      >
                        {track.title}
                      </div>
                      <div className="text-[11px] text-[#94B5B0] truncate">
                        {track.artist !== 'Unknown Artist' ? track.artist : track.fileName}
                      </div>
                    </div>

                    <span className="text-[11px] font-mono text-[#94B5B0] shrink-0">
                      {formatDuration(track.duration)}
                    </span>

                    <button
                      type="button"
                      onClick={(e) => toggleFavorite(track, e)}
                      className="p-1.5 rounded-full hover:bg-teal-500/10 transition shrink-0"
                      title={track.isFavorite ? 'Remove from favorites' : 'Add to favorites'}
                    >
                      <Heart
                        className={`w-4 h-4 ${
                          track.isFavorite
                            ? 'text-rose-500 fill-rose-500'
                            : 'text-teal-400/50 hover:text-white'
                        }`}
                      />
                    </button>
                  </div>
                )
              })
            )}
          </main>

          {/* Bottom Player Controls (Seek anywhere in the middle, Prev, Play/Pause, Next, Favorite) */}
          <footer className="shrink-0 bg-[#051211]/95 backdrop-blur-xl border-t border-teal-500/25 px-4 pt-2.5 pb-3.5 space-y-2">
            {/* Song info & Favorite */}
            <div className="flex items-center justify-between gap-3">
              <div className="min-w-0 flex-1">
                <div className="text-xs font-extrabold text-white truncate">
                  {liveCurrentTrack ? liveCurrentTrack.title : 'Tap any song to play'}
                </div>
                <div className="text-[11px] text-[#94B5B0] truncate">
                  {liveCurrentTrack
                    ? liveCurrentTrack.artist !== 'Unknown Artist'
                      ? liveCurrentTrack.artist
                      : liveCurrentTrack.fileName
                    : selectedFolderName}
                </div>
              </div>

              {liveCurrentTrack && (
                <button
                  type="button"
                  onClick={() => toggleFavorite(liveCurrentTrack)}
                  className="p-1.5 rounded-full hover:bg-teal-500/10 transition shrink-0"
                  title="Favorite"
                >
                  <Heart
                    className={`w-4 h-4 ${
                      liveCurrentTrack.isFavorite
                        ? 'text-rose-500 fill-rose-500'
                        : 'text-teal-400/60 hover:text-white'
                    }`}
                  />
                </button>
              )}
            </div>

            {/* Seek Slider (play from anywhere in the middle) */}
            <div className="flex items-center gap-2.5">
              <span className="text-[10px] font-mono text-[#94B5B0] w-9 text-right shrink-0">
                {formatDuration(currentTime)}
              </span>
              <input
                type="range"
                min={0}
                max={Math.max(duration, 1)}
                step={0.5}
                value={Math.min(currentTime, Math.max(duration, 1))}
                onChange={handleSeekChange}
                disabled={!liveCurrentTrack}
                className="flex-1 h-1.5 accent-[#19E6C8] bg-[#081A18] rounded-full cursor-pointer"
              />
              <span className="text-[10px] font-mono text-[#94B5B0] w-9 shrink-0">
                {formatDuration(duration)}
              </span>
            </div>

            {/* Transport Buttons */}
            <div className="flex items-center justify-center gap-6 pt-0.5">
              <button
                type="button"
                onClick={togglePlaybackOrder}
                className={`p-2 rounded-full transition ${
                  playbackOrder === 'mixed'
                    ? 'text-[#19E6C8] bg-teal-500/15'
                    : 'text-[#94B5B0] hover:text-white'
                }`}
                title={
                  playbackOrder === 'mixed'
                    ? 'Mixed Order (all songs play once before repeating)'
                    : 'In Order'
                }
              >
                {playbackOrder === 'mixed' ? (
                  <Shuffle className="w-4 h-4" />
                ) : (
                  <ListOrdered className="w-4 h-4" />
                )}
              </button>

              <button
                type="button"
                onClick={playPrevTrack}
                className="p-2 rounded-full text-white hover:bg-teal-500/15 transition active:scale-90"
                title="Previous song"
              >
                <SkipBack className="w-5 h-5 fill-current" />
              </button>

              <button
                type="button"
                onClick={togglePlayPause}
                className="w-11 h-11 rounded-full bg-[#19E6C8] hover:bg-[#2DD4BF] text-[#030707] flex items-center justify-center shadow-[0_0_20px_rgba(25,230,200,0.4)] transition active:scale-95"
                title={isPlaying ? 'Pause' : 'Play'}
              >
                {isPlaying ? (
                  <Pause className="w-5 h-5 fill-current" />
                ) : (
                  <Play className="w-5 h-5 fill-current ml-0.5" />
                )}
              </button>

              <button
                type="button"
                onClick={playNextTrack}
                className="p-2 rounded-full text-white hover:bg-teal-500/15 transition active:scale-90"
                title="Next song"
              >
                <SkipForward className="w-5 h-5 fill-current" />
              </button>

              <div className="w-8" />
            </div>
          </footer>
        </>
      )}
    </div>
  )
}

export default App
