// convert-dts-to-eac3.ts
import { execFile, spawn } from 'node:child_process';
import { access, rename, unlink } from 'node:fs/promises';
import path from 'node:path';
import { createInterface } from 'node:readline';
import { promisify } from 'node:util';

const execFileAsync = promisify(execFile);

interface FfprobeSideData {
    side_data_type?: string;
    dv_profile?: number;
}

interface FfprobeStream {
    index: number; // Global stream index from ffprobe / ffmpeg -i
    codec_type: string;
    codec_name?: string;
    channels?: number;
    disposition?: { attached_pic?: number };
    tags?: { language?: string; title?: string };
    side_data_list?: FfprobeSideData[];
}

interface FfprobeOutput {
    streams: FfprobeStream[];
}

function formatCommandForShell(binary: string, args: string[]): string {
    const quote = (value: string): string => {
        if (value.length === 0) return "''";
        if (/^[A-Za-z0-9_./:=+-]+$/.test(value)) return value;
        return `'${value.replace(/'/g, `'\\''`)}'`;
    };
    return [binary, ...args].map(quote).join(' ');
}

function runStreaming(binary: string, args: string[], label = binary): Promise<void> {
    return new Promise((resolve, reject) => {
        const child = spawn(binary, args, {
            stdio: ['ignore', 'ignore', 'pipe'],
        });

        if (!child.stderr) {
            reject(new Error(`${label} stderr stream was not available`));
            return;
        }

        let stderrTail = '';
        const rl = createInterface({ input: child.stderr });

        rl.on('line', (line) => {
            stderrTail = `${stderrTail}\n${line}`.slice(-8192);
            const trimmed = line.trim();
            if (!trimmed) return;
            if (trimmed.includes('time=')) {
                process.stdout.write(`\r\x1b[K[${label}] ${trimmed}`);
            } else {
                process.stdout.write(`\r\x1b[K[${label}] ${trimmed}\n`);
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
                reject(new Error(`${label} exited with code ${code}\n${stderrTail.trim()}`));
            }
        });
    });
}

async function probeAllStreams(inputPath: string): Promise<FfprobeStream[]> {
    const { stdout } = await execFileAsync('ffprobe', [
        '-v', 'error',
        '-show_entries',
        'stream=index,codec_type,codec_name,channels:stream_disposition=attached_pic:stream_tags=language,title:stream_side_data=side_data_type,dv_profile',
        '-of', 'json',
        inputPath,
    ]);

    const data = JSON.parse(stdout) as FfprobeOutput;
    return data.streams ?? [];
}

function hasDolbyVisionProfile7(stream: FfprobeStream): boolean {
    const list = stream.side_data_list ?? [];
    return list.some(
        (sd) =>
            (sd.side_data_type ?? '').toLowerCase().includes('dovi') &&
            sd.dv_profile === 7,
    );
}

function parseIndexSelection(spec: string | undefined, label: string): Set<number> | null {
    if (spec === undefined) return null; // null = all

    const trimmed = spec.trim();
    if (trimmed === '') return new Set<number>(); // empty = none

    const selected = new Set<number>();
    for (const rawPart of trimmed.split(',')) {
        const part = rawPart.trim();
        if (!/^\d+$/.test(part)) {
            throw new Error(
                `Invalid ${label} index "${part}" in selector "${spec}". Expected comma-separated integers.`,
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

    for (const [subOrdinal, stream] of subtitleStreams.entries()) {
        if (selectedGlobalIndices !== null && !selectedGlobalIndices.has(stream.index)) {
            continue;
        }

        const codec = (stream.codec_name ?? 'unknown').toLowerCase();
        const lang = sanitizeLang(stream.tags?.language);
        const ext = getSubtitleExtension(codec);
        const outPath = path.join(dir, `${base}.${stream.index}.${lang}${ext}`);

        const args = [
            '-y', '-nostdin', '-loglevel', 'warning',
            '-i', inputPath,
            '-map', `0:${stream.index}`,
            '-c', 'copy',
            outPath,
        ];

        console.log(
            `[SUB EXTRACT] #${subOrdinal} (stream ${stream.index}, ${codec}, ${lang}) -> ${path.basename(outPath)}`,
        );
        await runStreaming('ffmpeg', args, 'ffmpeg');
    }
}

async function isBinaryAvailable(binary: string): Promise<boolean> {
    try {
        await execFileAsync(binary, ['--version']);
        return true;
    } catch (err: unknown) {
        const code = (err as NodeJS.ErrnoException | undefined)?.code;
        return code !== 'ENOENT';
    }
}

async function stripProfile7Lossless(
    inputPath: string,
    videoStreamIndex: number,
    cleanHevcPath: string,
): Promise<void> {
    const ffArgs = [
        '-v', 'error',
        '-i', inputPath,
        '-map', `0:${videoStreamIndex}`,
        '-c:v', 'copy',
        '-bsf:v', 'hevc_mp4toannexb',
        '-f', 'hevc',
        '-',
    ];
    const dvArgs = ['remove', '-i', '-', '-o', cleanHevcPath];

    console.log(
        `[DV PIPELINE] ${formatCommandForShell('ffmpeg', ffArgs)} | ${formatCommandForShell('dovi_tool', dvArgs)}`,
    );

    await new Promise<void>((resolve, reject) => {
        const ff = spawn('ffmpeg', ffArgs, { stdio: ['ignore', 'pipe', 'pipe'] });
        const dv = spawn('dovi_tool', dvArgs, { stdio: ['pipe', 'ignore', 'pipe'] });

        let errText = '';
        const onLine = (prefix: string, chunk: Buffer) => {
            const text = chunk.toString();
            errText = `${errText}${text}`.slice(-8192);
            for (const rawLine of text.split(/\r?\n/)) {
                const trimmed = rawLine.trim();
                if (!trimmed) continue;
                process.stdout.write(`\r\x1b[K[${prefix}] ${trimmed}\n`);
            }
        };

        ff.stderr?.on('data', (d: Buffer) => onLine('ffmpeg-dv', d));
        dv.stderr?.on('data', (d: Buffer) => onLine('dovi_tool', d));

        ff.stdout?.pipe(dv.stdin!);

        ff.on('error', (err) => reject(err));
        dv.on('error', (err) => reject(err));

        dv.on('close', (code) => {
            if (code === 0) resolve();
            else reject(new Error(`dovi_tool remove failed (${code}): ${errText.trim()}`));
        });
    });
}

function parseCliArgs(argv: string[]): {
    target?: string;
    streamsSpec?: string;
    subtitleSpec?: string;
} {
    let target: string | undefined;
    let streamsSpec: string | undefined;
    let subtitleSpec: string | undefined;

    for (let i = 0; i < argv.length; i++) {
        const arg = argv[i];
        if (arg === '--streams' || arg === '-m' || arg === '--audio' || arg === '-a') {
            streamsSpec = argv[++i];
        } else if (arg.startsWith('--streams=')) {
            streamsSpec = arg.slice('--streams='.length);
        } else if (arg.startsWith('--audio=')) {
            streamsSpec = arg.slice('--audio='.length);
        } else if (arg === '--subs' || arg === '-s') {
            subtitleSpec = argv[++i];
        } else if (arg.startsWith('--subs=')) {
            subtitleSpec = arg.slice('--subs='.length);
        } else if (!target) {
            target = arg;
        } else if (streamsSpec === undefined) {
            streamsSpec = arg;
        } else if (subtitleSpec === undefined) {
            subtitleSpec = arg;
        }
    }

    return { target, streamsSpec, subtitleSpec };
}

async function processMkv(
    inputPath: string,
    streamsSpec?: string,
    subtitleSpec?: string,
): Promise<void> {
    await access(inputPath);

    if (path.extname(inputPath).toLowerCase() !== '.mkv') {
        throw new Error(`Expected an .mkv file, got: ${inputPath}`);
    }

    const selectedStreams = parseIndexSelection(streamsSpec, 'stream');
    const selectedSubtitles = parseIndexSelection(subtitleSpec, 'subtitle');

    const allStreams = await probeAllStreams(inputPath);
    const videoStreams = allStreams.filter(
        (s) => s.codec_type === 'video' && (s.disposition?.attached_pic ?? 0) === 0,
    );
    const audioStreams = allStreams.filter((s) => s.codec_type === 'audio');
    const subtitleStreams = allStreams.filter((s) => s.codec_type === 'subtitle');

    const dir = path.dirname(inputPath);
    const base = path.basename(inputPath, path.extname(inputPath));

    // 1. Extract selected (or all) subtitle streams
    await extractSubtitles(inputPath, subtitleStreams, dir, base, selectedSubtitles);

    // 2. Resolve video stream from unified selection (e.g. "0,2,3" -> video 0, audio 2,3)
    const mappedVideo = selectedStreams === null
        ? videoStreams.slice(0, 1)
        : videoStreams.filter((s) => selectedStreams.has(s.index));

    if (mappedVideo.length === 0) {
        throw new Error('No non-cover video stream matched the requested stream selection.');
    }
    const videoStream = mappedVideo[0];

    // 3. Resolve audio streams from unified selection
    const mappedAudio = selectedStreams === null
        ? audioStreams
        : audioStreams.filter((s) => selectedStreams.has(s.index));

    if (mappedAudio.length === 0) {
        throw new Error('No audio streams matched the requested stream selection.');
    }

    // 4. Losslessly remove DV Profile 7 if present on the selected video stream
    const hasDoviTool = await isBinaryAvailable('dovi_tool');
    const needsDvStrip = hasDolbyVisionProfile7(videoStream);

    if (needsDvStrip && !hasDoviTool) {
        console.warn(
            '[WARN] Profile 7 detected, but dovi_tool was not found in PATH (ENOENT). Falling back to ffmpeg filter_units (side-data header may remain).',
        );
    }

    const cleanHevcPath = path.join(dir, `${base}.dv7stripped.tmp.hevc`);
    const tempOutput = path.join(dir, `${base}.eac3.tmp.mkv`);
    const backupPath = path.join(dir, `${base}.dts.bak.mkv`);

    const ffmpegArgs: string[] = [
        '-y',
        '-nostdin',
        '-loglevel', 'warning',
        '-stats',
    ];

    if (needsDvStrip) {
        console.log(`[DV] Profile 7 detected on video stream ${videoStream.index}; stripping losslessly with dovi_tool...`);
        await stripProfile7Lossless(inputPath, videoStream.index, cleanHevcPath);

        ffmpegArgs.push(
            '-i', cleanHevcPath,
            '-i', inputPath,
            '-map', '0:v',
            '-c:v', 'copy',
        );
    } else {
        ffmpegArgs.push(
            '-i', inputPath,
            '-map', `0:${videoStream.index}`,
            '-c:v', 'copy',
        );
    }

    const audioInputIndex = needsDvStrip ? 1 : 0;

    ffmpegArgs.push(
        '-sn',
        '-map_metadata', String(audioInputIndex),
        '-map_chapters', String(audioInputIndex),
        '-metadata:s:v', 'title=',
        '-metadata:s:a', 'title=',
    );

    for (const stream of mappedAudio) {
        ffmpegArgs.push('-map', `${audioInputIndex}:${stream.index}`);
    }

    mappedAudio.forEach((stream, outAudioIdx) => {
        const codec = (stream.codec_name ?? '').toLowerCase();
        if (codec === 'eac3') {
            console.log(`[COPY]    outAudio #${outAudioIdx} (stream ${stream.index}, eac3)`);
            ffmpegArgs.push(`-c:a:${outAudioIdx}`, 'copy');
        } else {
            const channels = stream.channels ?? 6;
            const needsDownmix = codec === 'truehd' && channels >= 8;
            const bitrate = channels >= 6 ? '640k' : '384k';
            console.log(
                `[CONVERT] outAudio #${outAudioIdx} (stream ${stream.index}, ${codec}, ${channels}ch) -> eac3 @ ${bitrate}${needsDownmix ? ' (downmix 5.1)' : ''}`,
            );
            ffmpegArgs.push(
                `-c:a:${outAudioIdx}`, 'eac3',
                `-b:a:${outAudioIdx}`, bitrate,
            );
            if (needsDownmix) {
                ffmpegArgs.push(`-ac:a:${outAudioIdx}`, '6');
            }
        }
    });

    ffmpegArgs.push(tempOutput);

    console.log(`\nRunning ffmpeg -> ${tempOutput}`);
    console.log(formatCommandForShell('ffmpeg', ffmpegArgs));

    try {
        await runStreaming('ffmpeg', ffmpegArgs, 'ffmpeg');
    } finally {
        if (needsDvStrip) {
            await unlink(cleanHevcPath).catch(() => {});
        }
    }

    await rename(inputPath, backupPath);
    await rename(tempOutput, inputPath);

    console.log(`Done! Original backed up to: ${backupPath}`);
    console.log(`Done! Updated file: ${inputPath}`);
}

console.log('Version 1.3.1');
const { target, streamsSpec, subtitleSpec } = parseCliArgs(process.argv.slice(2));

if (!target) {
    console.error('Usage: node convert-dts-to-eac3.ts <file.mkv> [--streams "0,2,3"] [--subs "5,6"]');
    process.exitCode = 1;
} else {
    processMkv(path.resolve(target), streamsSpec, subtitleSpec).catch((err) => {
        console.error('Error:', err instanceof Error ? err.message : err);
        process.exitCode = 1;
    });
}