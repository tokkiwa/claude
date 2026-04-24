#!/bin/bash
exec python3 -c "
import json, sys, os
from datetime import datetime

data = json.load(sys.stdin)
model = data.get('model', {}) or {}
model_name = model.get('display_name', 'Claude')
model_id = (model.get('id') or '').lower()

CTX_COLORS   = ('\033[38;5;51m',  '\033[38;5;39m',  '\033[38;5;201m')  # cyan → blue → magenta
QUOTA_COLORS = ('\033[38;5;40m',  '\033[38;5;220m', '\033[38;5;196m')  # green → yellow → red
RESET = '\033[0m'

def bar(pct, palette, width=20):
    filled = max(0, min(width, int(round(pct / 100 * width))))
    b = '█' * filled + '░' * (width - filled)
    c = palette[0] if pct < 50 else palette[1] if pct < 80 else palette[2]
    return f'{c}{b}{RESET}'

parts = [f'[{model_name}]']

# --- current-session context usage ---
transcript = data.get('transcript_path')
used = None
if transcript and os.path.exists(transcript):
    try:
        size = os.path.getsize(transcript)
        read_from = max(0, size - 512 * 1024)
        with open(transcript, 'rb') as f:
            f.seek(read_from)
            tail = f.read()
        for line in reversed(tail.splitlines()):
            try:
                entry = json.loads(line.decode('utf-8', errors='ignore'))
            except Exception:
                continue
            msg = entry.get('message') or {}
            usage = msg.get('usage') or entry.get('usage')
            if usage:
                used = (
                    usage.get('input_tokens', 0)
                    + usage.get('cache_creation_input_tokens', 0)
                    + usage.get('cache_read_input_tokens', 0)
                )
                break
    except Exception:
        pass

window = 1_000_000 if ('1m' in model_id or '[1m]' in model_id) else 200_000
if used is not None:
    pct = used / window * 100
    parts.append(f'\033[38;5;45mctx{RESET} {bar(pct, CTX_COLORS)} {used/1000:.1f}k/{window//1000}k')

# --- 5-hour rate-limit quota ---
five_h = (data.get('rate_limits') or {}).get('five_hour') or {}
pct = five_h.get('used_percentage')
resets_at = five_h.get('resets_at')
if pct is not None:
    reset_time = datetime.fromtimestamp(resets_at).strftime('%m/%d %H:%M') if resets_at else '??'
    parts.append(f'\033[38;5;214m5h{RESET} {bar(pct, QUOTA_COLORS)} {pct:5.1f}% resets {reset_time}')

print('  '.join(parts))
"
