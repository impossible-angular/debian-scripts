// convert-dts-to-eac3.ts
// Run: node convert-dts-to-eac3.ts /path/to/movie.mkv
// Optional env: FFMPEG_DOCKER_IMAGE=debian-uplift-ffmpeg:trixie

import { execFile } from 'node:child_process';
import { access, rename } from 'node:fs/promises';
import path from 'node:path';
import { promisify } from 'node:util';

const execFileAsync = promisify(execFile);

const DOCKER_IMAGE = process.env.FFMPEG_DOCKER_IMAGE ?? 'debian-uplift-ffmpeg:trixie';
const CONTAINER_MEDIA_DIR = '/media';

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

function uidGidFlags(): string[] {
    if (typeof process.getuid === 'function' && typeof process.getgid === 'function') {
        return ['--user', `${process.getuid()}:${process.getgid()}`];
    }
    return [];
}

function runInDocker(
    tool: 'ffprobe' | 'ffmpeg',
    hostDir: string,
    mountMode: 'ro' | 'rw',
    args: string[],
    maxBuffer = 1024 * 1024 * 10,
): Promise<{ stdout: string; stderr: string }> {
    const dockerArgs = [
        'run',
        '--rm',
        ...uidGidFlags(),
        '--entrypoint', tool,
        '-v', `${hostDir}:${CONTAINER_MEDIA_DIR}:${mountMode}`,
        DOCKER_IMAGE,
        ...args,
    ];

    return execFileAsync('docker', dockerArgs, { maxBuffer });
}

async function probeAudioStreams(hostDir: string, fileName: string): Promise<FfprobeStream[]> {
    const { stdout } = await runInDocker('ffprobe', hostDir, 'ro', [
        '-v', 'error',
        '-select_streams', 'a',
        '-show_entries', 'stream=index,codec_type,codec_name,channels:stream_tags=language,title',
        '-of', 'json',
        path.posix.join(CONTAINER_MEDIA_DIR, fileName),
    ]);

    const data = JSON.parse(stdout) as FfprobeOutput;
    return data.streams ?? [];
}

async function convertDtsToEac3(inputPath: string): Promise<void> {
    await access(inputPath);

    if (path.extname(inputPath).toLowerCase() !== '.mkv') {
        throw new Error(`Expected an .mkv file, got: ${inputPath}`);
    }

    const hostDir = path.dirname(inputPath);
    const fileName = path.basename(inputPath);
    const base = path.basename(inputPath, path.extname(inputPath));

    const audioStreams = await probeAudioStreams(hostDir, fileName);
    if (audioStreams.length === 0) {
        console.log('No audio streams found. Nothing to do.');
        return;
    }

    const dtsAudioIndices: number[] = [];
    const ffmpegArgs: string[] = [
        '-y',
        '-i', path.posix.join(CONTAINER_MEDIA_DIR, fileName),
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

    const tempName = `${base}.eac3.tmp.mkv`;
    const tempOutput = path.join(hostDir, tempName);
    const backupPath = path.join(hostDir, `${base}.dts.bak.mkv`);

    ffmpegArgs.push(path.posix.join(CONTAINER_MEDIA_DIR, tempName));

    console.log(`\nRunning ffmpeg in ${DOCKER_IMAGE} -> ${tempOutput}\n`);
    await runInDocker('ffmpeg', hostDir, 'rw', ffmpegArgs, 1024 * 1024 * 20);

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