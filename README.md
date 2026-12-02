# Tunebox

A Spotify-style music player for iPhone that saves songs from YouTube, enhances them, and plays them fully offline.

**Everything runs on the iPhone.** There's no server, no PC and no Cloudflare: search, download, Smart Enhance and playback all happen inside the app.

## Features

- **Search** using YouTube Music's song search, so results are clean, with proper titles, artists and durations. Paste any YouTube link to grab a specific video.
- **Home** with a Continue Listening card, Daily Mix, Rediscover, On Repeat, and Trending charts for your favourite genres.
- **Library** with Songs, Favorites, Playlists and Artists, sortable by date, title, artist, plays or size.
- **Smart Enhance**, which repairs every song on the phone (see below).
- **Sound Studio**: a 10-band EQ with 15 presets, Nightcore, Slowed + Reverb, 8D audio, ambience, and a distortion-free volume boost.
- **36 themes**: classic, bold, light & pastel, anime (Sakura, Lo-fi Rain, Manga, Matsuri…), nature and retro. You can also pick any accent colour.
- **The basics**: background playback, lock-screen controls, AirPlay, a sleep timer, and songs visible in the Files app.

## Smart Enhance (on-device)

YouTube audio is AAC at about 128 kbps. Nothing can recreate the studio master, but the audible damage can be repaired. Each song is analysed first, then:

1. **Rumble removal**: a 20 Hz high-pass filter removes inaudible energy that wastes headroom.
2. **Missing highs restored**: YouTube's encoder cuts everything above about 16–17 kHz, which is why it can sound dull. Tunebox finds the exact cutoff and rebuilds that band with **spectral band replication**: the octave below the cutoff is copied up, phase-coherently, at a natural falling level. This is the same idea AAC-HE's SBR uses.
3. **Volume matching**: loudness is measured exactly like the ITU BS.1770 standard, and every song is brought to −14 LUFS so nothing is too loud or too quiet.
4. **Peak safety**: a look-ahead limiter keeps peaks under −1 dBFS. The final file is checked again after encoding.
5. **One clean encode**: AAC 256 kbps, or Apple Lossless.

The algorithms were prototyped and measured in Python before being written in Swift:
- The loudness meter matches ffmpeg's EBU R128 meter to within 0.03 LU.
- On YouTube-style audio, the missing 16.7–18.5 kHz band went from about −70 dB to about −12 dB.

| Quality (Settings → Sound Studio) | Per song | Notes |
|---|---|---|
| Smart Enhance (default) | about 8 MB | Recommended |
| Lossless | about 30 MB | Same enhancement, Apple Lossless |
| Original | about 4 MB | YouTube's audio untouched, just rewrapped |

Long-press any song to see exactly what was done to it.

## Build and install (no Mac needed)

1. Push this repo to GitHub. The **Actions** tab builds `Tunebox.ipa`; the first build takes a little longer because it downloads the YouTube library.
2. Download the **Tunebox-ipa** artifact and unzip it.
3. Install it with **Sideloadly**. A free Apple ID needs re-signing every 7 days; Sideloadly can auto-refresh it, and your songs are kept.

## Good to know

- **Downloads need the app open.** iOS gives apps only a little background time, so songs download fastest while Tunebox is open. Queued songs continue automatically the next time you open it.
- **When YouTube changes something**, Tunebox automatically falls back to YouTubeKit's backup extractor. If downloads still fail, the fix is usually a rebuild: re-run the GitHub Action to pull the latest YouTubeKit, then reinstall.
- **Thanks**: stream extraction is done by [YouTubeKit](https://github.com/alexeichhorn/YouTubeKit) (MIT licence).

## Note

This is a personal project. Downloading from YouTube goes against YouTube's Terms of Service, and copyright rules depend on where you live. Use it for your own listening, and don't redistribute what you download.
