// convert-dts-to-eac3.ts
// Run: node convert-dts-to-eac3.ts /path/to/movie.mkv

import { execFile } from 'node:child_process';
import { access, rename } from 'node:fs/promises';
import path from 'node:path';
import { promisify } from 'node:util';

const execFileAsync = promisify(execFile);

interface FfprobeStream {
    index: number;
    codec_type: string;
    codec_name?: string;
    channels?: number;
    tags?: { language?: string; title?: string };
}

interface FfprobeOutput {
    streams: FfprobeStream[];
}

async function probeAudioStreams(inputPath: string): Promise<FfprobeStream[]> {
    const { stdout } = await execFileAsync('ffprobe', [
        '-v', 'error',
        '-select_streams', 'a',
        '-show_entries', 'stream=index,codec_type,codec_name,channels:stream_tags=language,title',
        '-of', 'json',
        inputPath,
    ]);

    const data = JSON.parse(stdout) as FfprobeOutput;
    return data.streams ?? [];
}

async function convertDtsToEac3(inputPath: string): Promise<void> {
    await access(inputPath);

    if (path.extname(inputPath).toLowerCase() !== '.mkv') {
        throw new Error(`Expected an .mkv file, got: ${inputPath}`);
    }

    const audioStreams = await probeAudioStreams(inputPath);
    if (audioStreams.length === 0) {
        console.log('No audio streams found. Nothing to do.');
        return;
    }

    const dtsAudioIndices: number[] = [];
    const ffmpegArgs: string[] = [
        '-y',
        '-i', inputPath,
        '-map', '0',          // keep all video, audio, subtitle, and attachment streams
        '-map_metadata', '0',
        '-map_chapters', '0',
        '-c', 'copy',         // copy everything by default
    ];

    // ffmpeg audio output stream index (0-based across audio streams only)
    audioStreams.forEach((stream, audioIdx) => {
        const codec = (stream.codec_name ?? '').toLowerCase();
        const isDts = codec === 'dts' || codec === 'dca';

        if (isDts) {
            dtsAudioIndices.push(audioIdx);
            const channels = stream.channels ?? 6;
            const bitrate = channels >= 6 ? '640k' : '384k';
            const lang = stream.tags?.language ?? 'und';
            console.log(
                `[CONVERT] Audio #${audioIdx} (stream ${stream.index}, ${codec}, ${channels}ch, ${lang}) -> eac3 @ ${bitrate}`,
            );
            ffmpegArgs.push(`-c:a:${audioIdx}`, 'eac3', `-b:a:${audioIdx}`, bitrate);
        } else {
            console.log(
                `[COPY]    Audio #${audioIdx} (stream ${stream.index}, ${codec})`,
            );
        }
    });

    if (dtsAudioIndices.length === 0) {
        console.log('No DTS audio tracks detected. File left unchanged.');
        return;
    }

    const dir = path.dirname(inputPath);
    const base = path.basename(inputPath, path.extname(inputPath));
    const tempOutput = path.join(dir, `${base}.eac3.tmp.mkv`);
    const backupPath = path.join(dir, `${base}.dts.bak.mkv`);

    ffmpegArgs.push(tempOutput);

    console.log(`\nRunning ffmpeg -> ${tempOutput}\n`);
    await execFileAsync('ffmpeg', ffmpegArgs, { maxBuffer: 1024 * 1024 * 20 });

    // Safe swap: keep original as .dts.bak.mkv until you verify playback
    await rename(inputPath, backupPath);
    await rename(tempOutput, inputPath);

    console.log(`Done! Original backed up to: ${backupPath}`);
}

const target = process.argv[2];
if (!target) {
    console.error('Usage: node convert-dts-to-eac3.ts <file.mkv>');
    process.exitCode = 1;
} else {
    convertDtsToEac3(path.resolve(target)).catch((err) => {
        console.error('Error:', err instanceof Error ? err.message : err);
        process.exitCode = 1;
    });
}