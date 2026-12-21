// convert-dts-to-eac3.ts
import { execFile, spawn } from 'node:child_process';
import { access, rename } from 'node:fs/promises';
import path from 'node:path';
import { createInterface } from 'node:readline';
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

function formatCommandForShell(binary: string, args: string[]): string {
    const quote = (value: string): string => {
        if (value.length === 0) {
            return "''";
        }
        if (/^[A-Za-z0-9_./:=+-]+$/.test(value)) {
            return value;
        }
        return `'${value.replace(/'/g, `'\\''`)}'`;
    };

    return [binary, ...args].map(quote).join(' ');
}

function runFfmpegStreaming(args: string[]): Promise<void> {
    return new Promise((resolve, reject) => {
        const child = spawn('ffmpeg', args, {
            stdio: ['ignore', 'ignore', 'pipe'],
        });

        if (!child.stderr) {
            reject(new Error('ffmpeg stderr stream was not available'));
            return;
        }

        let stderrTail = '';
        const rl = createInterface({ input: child.stderr });

        rl.on('line', (line) => {
            stderrTail = `${stderrTail}\n${line}`.slice(-8192);
            const trimmed = line.trim();
            if (!trimmed) return;

            if (trimmed.includes('time=')) {
                process.stdout.write(`\r\x1b[K[ffmpeg] ${trimmed}`);
            } else {
                process.stdout.write(`\r\x1b[K[ffmpeg] ${trimmed}\n`);
            }
        });

        child.on('error', (err) => {
            rl.close();
            process.stdout.write('\n');
            reject(err);
        });

        child.on('close', (code) => {
            rl.close();
            process.stdout.write('\n');
            if (code === 0) {
                resolve();
            } else {
                reject(new Error(`ffmpeg exited with code ${code}\n${stderrTail.trim()}`));
            }
        });
    });
}

async function probeStreams(inputPath: string, streamSelector: 'a' | 's'): Promise<FfprobeStream[]> {
    const { stdout } = await execFileAsync('ffprobe', [
        '-v', 'error',
        '-select_streams', streamSelector,
        '-show_entries', 'stream=index,codec_type,codec_name,channels:stream_tags=language,title',
        '-of', 'json',
        inputPath,
    ]);

    const data = JSON.parse(stdout) as FfprobeOutput;
    return data.streams ?? [];
}

function getSubtitleExtension(codecName: string): string {
    switch (codecName.toLowerCase()) {
        case 'subrip':
        case 'srt':
            return '.srt';
        case 'ass':
            return '.ass';
        case 'ssa':
            return '.ssa';
        case 'webvtt':
            return '.vtt';
        case 'hdmv_pgs_subtitle':
        case 'pgs':
            return '.sup';
        case 'dvd_subtitle':
        case 'dvdsub':
            return '.sub';
        default:
            return '.mks';
    }
}

function sanitizeLang(lang?: string): string {
    const cleaned = (lang ?? 'und').toLowerCase().replace(/[^a-z0-9_-]/g, '');
    return cleaned || 'und';
}

async function extractSubtitles(
    inputPath: string,
    subtitleStreams: FfprobeStream[],
    dir: string,
    base: string,
): Promise<void> {
    if (subtitleStreams.length === 0) {
        console.log('No subtitle streams found to extract.');
        return;
    }

    for (const [subIdx, stream] of subtitleStreams.entries()) {
        const codec = (stream.codec_name ?? 'unknown').toLowerCase();
        const lang = sanitizeLang(stream.tags?.language);
        const ext = getSubtitleExtension(codec);
        const outPath = path.join(dir, `${base}.${subIdx}.${lang}${ext}`);

        const args = [
            '-y',
            '-nostdin',
            '-loglevel', 'warning',
            '-i', inputPath,
            '-map', `0:s:${subIdx}`,
            '-c', 'copy',
            outPath,
        ];

        console.log(
            `[SUB EXTRACT] Subtitle #${subIdx} (stream ${stream.index}, ${codec}, ${lang}) -> ${path.basename(outPath)}`,
        );
        console.log(`${formatCommandForShell('ffmpeg', args)}`);

        try {
            await runFfmpegStreaming(args);
        } catch (err) {
            const msg = err instanceof Error ? err.message : String(err);
            console.warn(`[WARN] Failed to extract subtitle #${subIdx} (${codec}): ${msg}`);
        }
    }
}

async function convertDtsToEac3(inputPath: string): Promise<void> {
    await access(inputPath);

    if (path.extname(inputPath).toLowerCase() !== '.mkv') {
        throw new Error(`Expected an .mkv file, got: ${inputPath}`);
    }

    const [audioStreams, subtitleStreams] = await Promise.all([
        probeStreams(inputPath, 'a'),
        probeStreams(inputPath, 's'),
    ]);

    const dir = path.dirname(inputPath);
    const base = path.basename(inputPath, path.extname(inputPath));

    await extractSubtitles(inputPath, subtitleStreams, dir, base);

    if (audioStreams.length === 0) {
        console.log('No audio streams found. Nothing to remux.');
        return;
    }

    const convertedAudioIndices: number[] = [];
    const ffmpegArgs: string[] = [
        '-y',
        '-nostdin',
        '-loglevel', 'warning',
        '-stats',
        '-i', inputPath,
        '-map', '0:v',
        '-map', '0:a',
        '-map_metadata', '0',
        '-map_chapters', '0',
        '-c', 'copy',
        '-sn',
    ];

    audioStreams.forEach((stream, audioIdx) => {
        const codec = (stream.codec_name ?? '').toLowerCase();
        const isTarget = codec === 'dts' || codec === 'dca' || codec === 'truehd';

        if (isTarget) {
            convertedAudioIndices.push(audioIdx);
            const channels = stream.channels ?? 6;
            const needsDownmix = codec === 'truehd' && channels >= 8;
            const bitrate = channels >= 6 ? '640k' : '384k';
            const lang = sanitizeLang(stream.tags?.language);
            console.log(
                `[CONVERT] Audio #${audioIdx} (stream ${stream.index}, ${codec}, ${channels}ch, ${lang}) -> eac3 @ ${bitrate}${needsDownmix ? ' (downmix 5.1)' : ''}`,
            );
            ffmpegArgs.push(`-c:a:${audioIdx}`, 'eac3', `-b:a:${audioIdx}`, bitrate);
            if (needsDownmix) {
                ffmpegArgs.push(`-ac:a:${audioIdx}`, '6');
            }
        } else {
            console.log(
                `[COPY]    Audio #${audioIdx} (stream ${stream.index}, ${codec})`,
            );
        }
    });

    if (convertedAudioIndices.length === 0 && subtitleStreams.length === 0) {
        console.log('No DTS/TrueHD audio or subtitle tracks to process. File left unchanged.');
        return;
    }

    const tempOutput = path.join(dir, `${base}.eac3.tmp.mkv`);
    const backupPath = path.join(dir, `${base}.dts.bak.mkv`);

    ffmpegArgs.push(tempOutput);

    console.log(`\nRunning ffmpeg -> ${tempOutput}`);
    console.log(`${formatCommandForShell('ffmpeg', ffmpegArgs)}\n`);
    await runFfmpegStreaming(ffmpegArgs);

    await rename(inputPath, backupPath);
    await rename(tempOutput, inputPath);

    console.log(`Done! Original backed up to: ${backupPath}`);
}

console.log('Version 1.0.4');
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