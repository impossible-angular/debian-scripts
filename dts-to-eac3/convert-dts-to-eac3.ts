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
        '-nostdin',
        '-loglevel', 'warning',
        '-stats',
        '-i', inputPath,
        '-map', '0',
        '-map_metadata', '0',
        '-map_chapters', '0',
        '-c', 'copy',
    ];

    audioStreams.forEach((stream, audioIdx) => {
        const codec = (stream.codec_name ?? '').toLowerCase();
        const isTarget = codec === 'dts' || codec === 'dca' || codec === 'truehd';

        if (isTarget) {
            dtsAudioIndices.push(audioIdx);
            const channels = stream.channels ?? 6;
            const needsDownmix = codec === 'truehd' && channels >= 8;
            const bitrate = channels >= 6 ? '640k' : '384k';
            const lang = stream.tags?.language ?? 'und';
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

    if (dtsAudioIndices.length === 0) {
        console.log('No DTS or TrueHD audio tracks detected. File left unchanged.');
        return;
    }

    const dir = path.dirname(inputPath);
    const base = path.basename(inputPath, path.extname(inputPath));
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

console.log('Version 1.0.2');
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