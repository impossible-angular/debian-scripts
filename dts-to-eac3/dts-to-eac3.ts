// convert-dts-to-eac3.ts
import { execFile, spawn } from 'node:child_process';
import { access, rename } from 'node:fs/promises';
import path from 'node:path';
import { createInterface } from 'node:readline';
import { promisify } from 'node:util';

const execFileAsync = promisify(execFile);

interface FfprobeStream {
    index: number; // Global stream index from ffprobe / ffmpeg -i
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

function parseIndexSelection(spec: string | undefined, label: string): Set<number> | null {
    if (spec === undefined) {
        return null; // null = all
    }

    const trimmed = spec.trim();
    if (trimmed === '') {
        return new Set<number>(); // empty set = none
    }

    const selected = new Set<number>();
    for (const rawPart of trimmed.split(',')) {
        const part = rawPart.trim();
        if (!/^\d+$/.test(part)) {
            throw new Error(
                `Invalid ${label} index "${part}" in selector "${spec}". Expected comma-separated non-negative integers.`,
            );
        }
        selected.add(Number.parseInt(part, 10));
    }

    return selected;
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
    selectedGlobalIndices: Set<number> | null,
): Promise<void> {
    if (subtitleStreams.length === 0) {
        console.log('No subtitle streams found to extract.');
        return;
    }

    if (selectedGlobalIndices !== null) {
        const knownIndices = new Set(subtitleStreams.map((s) => s.index));
        for (const idx of selectedGlobalIndices) {
            if (!knownIndices.has(idx)) {
                console.warn(`[WARN] Requested global subtitle index ${idx} was not found in subtitle streams.`);
            }
        }
    }

    let extractedCount = 0;

    for (const [subOrdinal, stream] of subtitleStreams.entries()) {
        if (selectedGlobalIndices !== null && !selectedGlobalIndices.has(stream.index)) {
            continue;
        }

        const codec = (stream.codec_name ?? 'unknown').toLowerCase();
        const lang = sanitizeLang(stream.tags?.language);
        const ext = getSubtitleExtension(codec);
        const outPath = path.join(dir, `${base}.${stream.index}.${lang}${ext}`);

        const args = [
            '-y',
            '-nostdin',
            '-loglevel', 'warning',
            '-i', inputPath,
            '-map', `0:${stream.index}`,
            '-c', 'copy',
            outPath,
        ];

        console.log(
            `[SUB EXTRACT] Subtitle #${subOrdinal} (global stream ${stream.index}, ${codec}, ${lang}) -> ${path.basename(outPath)}`,
        );
        console.log(`${formatCommandForShell('ffmpeg', args)}`);

        try {
            await runFfmpegStreaming(args);
            extractedCount++;
        } catch (err) {
            const msg = err instanceof Error ? err.message : String(err);
            console.warn(`[WARN] Failed to extract subtitle #${subOrdinal} (stream ${stream.index}, ${codec}): ${msg}`);
        }
    }

    if (selectedGlobalIndices !== null && extractedCount === 0) {
        console.log('No matching subtitle streams extracted for the requested selection.');
    }
}

function parseCliArgs(argv: string[]): {
    target?: string;
    audioSpec?: string;
    subtitleSpec?: string;
} {
    let target: string | undefined;
    let audioSpec: string | undefined;
    let subtitleSpec: string | undefined;

    for (let i = 0; i < argv.length; i++) {
        const arg = argv[i];
        if (arg === '--audio' || arg === '-a') {
            audioSpec = argv[++i];
        } else if (arg.startsWith('--audio=')) {
            audioSpec = arg.slice('--audio='.length);
        } else if (arg === '--subs' || arg === '-s') {
            subtitleSpec = argv[++i];
        } else if (arg.startsWith('--subs=')) {
            subtitleSpec = arg.slice('--subs='.length);
        } else if (!target) {
            target = arg;
        } else if (audioSpec === undefined) {
            // Backward-compatible positional order: <file.mkv> [audio_indices] [subtitle_indices]
            audioSpec = arg;
        } else if (subtitleSpec === undefined) {
            subtitleSpec = arg;
        }
    }

    return { target, audioSpec, subtitleSpec };
}

async function dtsToEac3(
    inputPath: string,
    audioSpec?: string,
    subtitleSpec?: string,
): Promise<void> {
    await access(inputPath);

    if (path.extname(inputPath).toLowerCase() !== '.mkv') {
        throw new Error(`Expected an .mkv file, got: ${inputPath}`);
    }

    const selectedAudio = parseIndexSelection(audioSpec, 'audio');
    const selectedSubtitles = parseIndexSelection(subtitleSpec, 'subtitle');

    const [audioStreams, subtitleStreams] = await Promise.all([
        probeStreams(inputPath, 'a'),
        probeStreams(inputPath, 's'),
    ]);

    const dir = path.dirname(inputPath);
    const base = path.basename(inputPath, path.extname(inputPath));

    await extractSubtitles(inputPath, subtitleStreams, dir, base, selectedSubtitles);

    if (audioStreams.length === 0) {
        console.log('No audio streams found. Nothing to remux.');
        return;
    }

    const mappedAudio = selectedAudio === null
        ? audioStreams
        : audioStreams.filter((stream) => selectedAudio.has(stream.index));

    if (selectedAudio !== null) {
        const foundIndices = new Set(mappedAudio.map((s) => s.index));
        for (const idx of selectedAudio) {
            if (!foundIndices.has(idx)) {
                console.warn(`[WARN] Requested global audio index ${idx} was not found in audio streams.`);
            }
        }
    }

    if (mappedAudio.length === 0) {
        throw new Error('No audio streams matched the requested global audio index filter.');
    }

    const convertedAudioIndices: number[] = [];
    const ffmpegArgs: string[] = [
        '-y',
        '-nostdin',
        '-loglevel', 'warning',
        '-stats',
        '-i', inputPath,
        '-map', '0:0',
        '-c:v', 'copy',
        '-bsf:v', 'filter_units=remove_types=62-63',
        '-sn',
        '-map_metadata', '0',
        '-map_chapters', '0',
        '-metadata:s:v', 'title=',
        '-metadata:s:a', 'title=',
    ];

    // Map only the selected global audio indices (e.g. 0:1, 0:2, 0:4)
    for (const stream of mappedAudio) {
        ffmpegArgs.push('-map', `0:${stream.index}`);
    }

    // FFmpeg output audio selectors (:a:0, :a:1, ...) are 0-based in mapped order
    mappedAudio.forEach((stream, outAudioIdx) => {
        const codec = (stream.codec_name ?? '').toLowerCase();
        const isTarget = codec === 'dts' || codec === 'dca' || codec === 'truehd';

        if (isTarget) {
            const channels = stream.channels ?? 6;
            const needsDownmix = codec === 'truehd' && channels >= 8;
            const bitrate = channels >= 6 ? '640k' : '384k';
            const lang = sanitizeLang(stream.tags?.language);

            console.log(
                `[CONVERT] outAudio #${outAudioIdx} (global stream ${stream.index}, ${codec}, ${channels}ch, ${lang}) -> eac3 @ ${bitrate}${needsDownmix ? ' (downmix 5.1)' : ''}`,
            );

            ffmpegArgs.push(
                `-c:a:${outAudioIdx}`, 'eac3',
                `-b:a:${outAudioIdx}`, bitrate,
            );
            if (needsDownmix) {
                ffmpegArgs.push(`-ac:a:${outAudioIdx}`, '6');
            }
            convertedAudioIndices.push(outAudioIdx);
        } else {
            console.log(
                `[COPY]    outAudio #${outAudioIdx} (global stream ${stream.index}, ${codec})`,
            );
            ffmpegArgs.push(`-c:a:${outAudioIdx}`, 'copy');
        }
    });

    // if (convertedAudioIndices.length === 0 && subtitleStreams.length === 0) {
    //     console.log('No DTS/TrueHD audio or subtitle tracks to process. File left unchanged.');
    //     return;
    // }

    const tempOutput = path.join(dir, `${base}.eac3.tmp.mkv`);
    const backupPath = path.join(dir, `${base}.dts.bak.mkv`);

    ffmpegArgs.push(tempOutput);

    console.log(`\nRunning ffmpeg -> ${tempOutput}`);
    console.log(`${formatCommandForShell('ffmpeg', ffmpegArgs)}\n`);
    await runFfmpegStreaming(ffmpegArgs);

    await rename(inputPath, backupPath);
    await rename(tempOutput, inputPath);

    console.log(`Done! Original ${inputPath} backed up to: ${backupPath}`);
    console.log(`Done! Out ${tempOutput} overwrote original: ${inputPath}`);
}

console.log('Version 1.2.1');
const { target, audioSpec, subtitleSpec } = parseCliArgs(process.argv.slice(2));

if (!target) {
    console.error('Usage: node convert-dts-to-eac3.ts <file.mkv> [--audio 1,2,4] [--subs 5,6]');
    console.error('   or: node convert-dts-to-eac3.ts <file.mkv> [audio_indices] [subtitle_indices]');
    console.error('Example: node convert-dts-to-eac3.ts /media/video.mkv --audio "1,2,4" --subs "5,6"');
    process.exitCode = 1;
} else {
    dtsToEac3(path.resolve(target), audioSpec, subtitleSpec).catch((err) => {
        console.error('Error:', err instanceof Error ? err.message : err);
        process.exitCode = 1;
    });
}