// convert-dts-to-eac3.ts
import { execFile, spawn } from 'node:child_process';
import { access, mkdtemp, rename, rm, unlink } from 'node:fs/promises';
import path from 'node:path';
import { createInterface } from 'node:readline';
import { promisify } from 'node:util';

const execFileAsync = promisify(execFile);

const PROBE_ARGS = ['-probesize', '50M', '-analyzeduration', '50M'];

interface FfprobeSideData {
    side_data_type?: string;
    dv_profile?: number;
}

interface FfprobeStream {
    index: number;
    codec_type: string;
    codec_name?: string;
    r_frame_rate?: string;
    avg_frame_rate?: string;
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
        const child = spawn(binary, args, { stdio: ['ignore', 'ignore', 'pipe'] });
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
            if (code === 0) resolve();
            else reject(new Error(`${label} exited with code ${code}\n${stderrTail.trim()}`));
        });
    });
}

async function probeAllStreams(inputPath: string): Promise<FfprobeStream[]> {
    const { stdout } = await execFileAsync('ffprobe', [
        '-v', 'error',
        ...PROBE_ARGS,
        '-show_entries',
        'stream=index,codec_type,codec_name,r_frame_rate,avg_frame_rate,channels:stream_disposition=attached_pic:stream_tags=language,title:stream_side_data=side_data_type,dv_profile',
        '-of', 'json',
        inputPath,
    ]);
    return (JSON.parse(stdout) as FfprobeOutput).streams ?? [];
}

function hasDolbyVisionProfile7(stream: FfprobeStream): boolean {
    return (stream.side_data_list ?? []).some(
        (sd) => (sd.side_data_type ?? '').toLowerCase().includes('dovi') && sd.dv_profile === 7,
    );
}

function parseFrameRateParts(stream: FfprobeStream): { num: number; den: number; raw: string } {
    for (const candidate of [stream.r_frame_rate, stream.avg_frame_rate]) {
        const trimmed = candidate?.trim();
        if (!trimmed || trimmed === '0/0') continue;
        const parts = trimmed.split('/').map((n) => Number.parseInt(n.trim(), 10));
        if (parts.length === 2 && parts[0] > 0 && parts[1] > 0) {
            return { num: parts[0], den: parts[1], raw: `${parts[0]}/${parts[1]}` };
        }
        const numeric = Number.parseFloat(trimmed);
        if (Number.isFinite(numeric) && numeric > 0) {
            const den = 1000;
            return { num: Math.round(numeric * den), den, raw: trimmed };
        }
    }
    return { num: 24000, den: 1001, raw: '24000/1001' };
}

function parseIndexSelection(spec: string | undefined, label: string): Set<number> | null {
    if (spec === undefined) return null;
    const trimmed = spec.trim();
    if (trimmed === '') return new Set<number>();

    const selected = new Set<number>();
    for (const rawPart of trimmed.split(',')) {
        const part = rawPart.trim();
        if (!/^\d+$/.test(part)) {
            throw new Error(`Invalid ${label} index "${part}" in selector "${spec}".`);
        }
        selected.add(Number.parseInt(part, 10));
    }
    return selected;
}

function getSubtitleExtension(codecName: string): string {
    switch (codecName.toLowerCase()) {
        case 'subrip':
        case 'srt': return '.srt';
        case 'ass': return '.ass';
        case 'ssa': return '.ssa';
        case 'webvtt': return '.vtt';
        case 'hdmv_pgs_subtitle':
        case 'pgs': return '.sup';
        case 'dvd_subtitle':
        case 'dvdsub': return '.sub';
        default: return '.mks';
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
    for (const [subOrdinal, stream] of subtitleStreams.entries()) {
        if (selectedGlobalIndices !== null && !selectedGlobalIndices.has(stream.index)) continue;

        const codec = (stream.codec_name ?? 'unknown').toLowerCase();
        const lang = sanitizeLang(stream.tags?.language);
        const outPath = path.join(dir, `${base}.${stream.index}.${lang}${getSubtitleExtension(codec)}`);

        console.log(`[SUB EXTRACT] #${subOrdinal} (stream ${stream.index}, ${codec}, ${lang}) -> ${path.basename(outPath)}`);
        await runStreaming('ffmpeg', [
            '-y', '-nostdin', '-loglevel', 'warning',
            ...PROBE_ARGS,
            '-i', inputPath,
            '-map', `0:${stream.index}`,
            '-c', 'copy',
            outPath,
        ]);
    }
}

async function isBinaryAvailable(binary: string): Promise<boolean> {
    try {
        await execFileAsync(binary, ['--version']);
        return true;
    } catch (err: unknown) {
        return (err as NodeJS.ErrnoException | undefined)?.code !== 'ENOENT';
    }
}

async function stripProfile7Lossless(
    inputPath: string,
    videoStreamIndex: number,
    cleanHevcPath: string,
): Promise<void> {
    const ffArgs = [
        '-v', 'error',
        ...PROBE_ARGS,
        '-i', inputPath,
        '-map', `0:${videoStreamIndex}`,
        '-c:v', 'copy',
        '-bsf:v', 'hevc_mp4toannexb',
        '-f', 'hevc',
        '-',
    ];
    const dvArgs = ['remove', '-i', '-', '-o', cleanHevcPath];

    console.log(`[DV PIPELINE] ${formatCommandForShell('ffmpeg', ffArgs)} | ${formatCommandForShell('dovi_tool', dvArgs)}`);

    await new Promise<void>((resolve, reject) => {
        const ff = spawn('ffmpeg', ffArgs, { stdio: ['ignore', 'pipe', 'pipe'] });
        const dv = spawn('dovi_tool', dvArgs, { stdio: ['pipe', 'ignore', 'pipe'] });

        let errText = '';
        const onLine = (prefix: string, chunk: Buffer) => {
            const text = chunk.toString();
            errText = `${errText}${text}`.slice(-8192);
            for (const rawLine of text.split(/\r?\n/)) {
                const trimmed = rawLine.trim();
                if (trimmed) process.stdout.write(`\r\x1b[K[${prefix}] ${trimmed}\n`);
            }
        };

        ff.stderr?.on('data', (d: Buffer) => onLine('ffmpeg-dv', d));
        dv.stderr?.on('data', (d: Buffer) => onLine('dovi_tool', d));
        ff.stdout?.pipe(dv.stdin!);

        ff.on('error', reject);
        dv.on('error', reject);
        dv.on('close', (code) => {
            if (code === 0) resolve();
            else reject(new Error(`dovi_tool remove failed (${code}): ${errText.trim()}`));
        });
    });
}

interface ExtractedAudioTrack {
    stream: FfprobeStream;
    filePath: string;
}

async function extractAndConvertAudioTracks(
    inputPath: string,
    audioStreams: FfprobeStream[],
    workDir: string,
): Promise<ExtractedAudioTrack[]> {
    const results: ExtractedAudioTrack[] = [];

    for (const [idx, stream] of audioStreams.entries()) {
        const codec = (stream.codec_name ?? '').toLowerCase();
        const lang = sanitizeLang(stream.tags?.language);
        const channels = stream.channels ?? 6;
        const isEac3 = codec === 'eac3';
        const outPath = path.join(workDir, `audio_${idx}_${stream.index}_${lang}.mka`);

        const args = [
            '-y', '-nostdin', '-loglevel', 'warning',
            ...PROBE_ARGS,
            '-i', inputPath,
            '-map', `0:${stream.index}`,
            '-vn', '-sn', '-dn',
        ];

        if (isEac3) {
            console.log(`[AUDIO EXTRACT/COPY] stream ${stream.index} (${lang}, eac3)`);
            args.push('-c:a', 'copy', outPath);
        } else {
            const needsDownmix = codec === 'truehd' && channels >= 8;
            const bitrate = channels >= 6 ? '640k' : '384k';
            console.log(
                `[AUDIO EXTRACT/CONVERT] stream ${stream.index} (${lang}, ${codec}, ${channels}ch) -> eac3 @ ${bitrate}${needsDownmix ? ' (downmix 5.1)' : ''}`,
            );
            args.push('-c:a', 'eac3', '-b:a', bitrate);
            if (needsDownmix) args.push('-ac', '6');
            args.push(outPath);
        }

        await runStreaming('ffmpeg', args, `audio#${idx}`);
        results.push({ stream, filePath: outPath });
    }

    return results;
}

async function muxHevcToMkv(
    hevcPath: string,
    fps: { num: number; den: number; raw: string },
    outMkvPath: string,
): Promise<void> {
    const tsExpr = `N*1000000*${fps.den}/${fps.num}`;
    const bsf = `setts=pts='if(eq(PTS,NOPTS),${tsExpr},PTS)':dts='if(eq(DTS,NOPTS),${tsExpr},DTS)'`;

    const buildArgs = (bsfFilter?: string): string[] => {
        const args = [
            '-y', '-nostdin', '-loglevel', 'warning', '-stats',
            '-f', 'hevc',
            '-i', hevcPath,
            '-c:v', 'copy',
        ];
        if (bsfFilter) {
            args.push('-bsf:v', bsfFilter, '-video_track_timescale', '1000000');
        }
        args.push(outMkvPath);
        return args;
    };

    const primaryArgs = buildArgs(bsf);
    console.log(`[DV MUX] ${formatCommandForShell('ffmpeg', primaryArgs)}`);

    try {
        await runStreaming('ffmpeg', primaryArgs, 'dv-mux');
    } catch (err) {
        const msg = err instanceof Error ? err.message : String(err);
        const unsupportedExpr = msg.includes('setts') || msg.includes('Option not found') || msg.includes('Invalid argument');
        if (!unsupportedExpr) throw err;

        const fallbackArgs = [
            '-y', '-nostdin', '-loglevel', 'warning', '-stats',
            '-r', fps.raw,
            '-f', 'hevc',
            '-i', hevcPath,
            '-c:v', 'copy',
            '-fflags', '+genpts',
            outMkvPath,
        ];
        console.warn('[DV MUX] setts expression not supported by this ffmpeg build; retrying with -r/-fflags +genpts...');
        console.log(`[DV MUX] ${formatCommandForShell('ffmpeg', fallbackArgs)}`);
        await runStreaming('ffmpeg', fallbackArgs, 'dv-mux');
    }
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

    await extractSubtitles(inputPath, subtitleStreams, dir, base, selectedSubtitles);

    const mappedVideo = selectedStreams === null
        ? videoStreams.slice(0, 1)
        : videoStreams.filter((s) => selectedStreams.has(s.index));
    if (mappedVideo.length === 0) {
        throw new Error('No non-cover video stream matched the requested stream selection.');
    }
    const videoStream = mappedVideo[0];

    const mappedAudio = selectedStreams === null
        ? audioStreams
        : audioStreams.filter((s) => selectedStreams.has(s.index));
    if (mappedAudio.length === 0) {
        throw new Error('No audio streams matched the requested stream selection.');
    }

    const hasDoviTool = await isBinaryAvailable('dovi_tool');
    const needsDvStrip = hasDolbyVisionProfile7(videoStream);
    if (needsDvStrip && !hasDoviTool) {
        throw new Error('Dolby Vision Profile 7 detected, but dovi_tool is not installed in PATH.');
    }

    const workDir = await mkdtemp(path.join(dir, `.${base}.work.`));
    const cleanHevcPath = path.join(workDir, 'video.dv7stripped.hevc');
    const cleanVideoMkvPath = path.join(workDir, 'video.dv7stripped.mkv');
    const tempOutput = path.join(dir, `${base}.eac3.tmp.mkv`);
    const backupPath = path.join(dir, `${base}.dts.bak.mkv`);
    let swapped = false;

    try {
        // Stage 1: Extract & convert all selected audio streams into MKA containers
        const extractedAudio = await extractAndConvertAudioTracks(inputPath, mappedAudio, workDir);

        // Stage 2: Optional DV Profile 7 strip + timestamped MKV wrap
        if (needsDvStrip) {
            const fps = parseFrameRateParts(videoStream);
            console.log(`[DV] Profile 7 detected on video stream ${videoStream.index} (${fps.raw}); stripping with dovi_tool...`);
            await stripProfile7Lossless(inputPath, videoStream.index, cleanHevcPath);
            await muxHevcToMkv(cleanHevcPath, fps, cleanVideoMkvPath);
        }

        // Stage 3: Final mux (all inputs are containers with real timestamps)
        const muxArgs: string[] = [
            '-y', '-nostdin', '-loglevel', 'warning', '-stats',
            ...PROBE_ARGS,
        ];

        if (needsDvStrip) {
            muxArgs.push('-i', cleanVideoMkvPath);
        } else {
            muxArgs.push('-i', inputPath);
        }

        for (const track of extractedAudio) {
            muxArgs.push('-i', track.filePath);
        }

        if (needsDvStrip) {
            muxArgs.push('-map', '0:v:0');
        } else {
            muxArgs.push('-map', `0:${videoStream.index}`);
        }

        extractedAudio.forEach((_, i) => {
            muxArgs.push('-map', `${i + 1}:a:0`);
        });

        muxArgs.push(
            '-c', 'copy',
            '-sn',
            '-map_metadata', '0',
            '-map_chapters', '0',
            '-metadata:s:v', 'title=',
        );

        extractedAudio.forEach((track, i) => {
            const lang = track.stream.tags?.language;
            const title = track.stream.tags?.title;
            if (lang) muxArgs.push(`-metadata:s:a:${i}`, `language=${lang}`);
            if (title) muxArgs.push(`-metadata:s:a:${i}`, `title=${title}`);
        });

        muxArgs.push(tempOutput);

        console.log(`\n[MUX] -> ${tempOutput}`);
        console.log(formatCommandForShell('ffmpeg', muxArgs));
        await runStreaming('ffmpeg', muxArgs, 'mux');

        await rename(inputPath, backupPath);
        await rename(tempOutput, inputPath);
        swapped = true;

        console.log(`Done! Original backed up to: ${backupPath}`);
        console.log(`Done! Updated file: ${inputPath}`);
    } finally {
        if (!swapped) {
            await unlink(tempOutput).catch(() => {});
        }
        await rm(workDir, { recursive: true, force: true }).catch(() => {});
    }
}

console.log('Version 1.4.2');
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