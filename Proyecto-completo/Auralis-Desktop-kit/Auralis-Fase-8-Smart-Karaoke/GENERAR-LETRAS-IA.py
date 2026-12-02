#!/usr/bin/env python3
"""Generates word-level lyrics timings for audio you have permission to process.

Requires Python, ffmpeg and the third-party whisperx package. Models download on first use.
Windows example:
  python GENERAR-LETRAS-IA.py "C:\\Musica\\cancion.wav" --video-id VIDEO_ID --output-dir "C:\\...\\aligned_lyrics"
"""
import argparse
import json
import re
from pathlib import Path


def main():
    p = argparse.ArgumentParser(description='WhisperX -> Auralis JSON word sync (local audio only)')
    p.add_argument('audio', type=Path, help='Archivo de audio local autorizado')
    p.add_argument('--video-id', required=True, help='Identificador de video/cancion de YouTube Music')
    p.add_argument('--output-dir', required=True, type=Path, help='Directorio aligned_lyrics dentro de datos de Auralis')
    p.add_argument('--model', default='small', help='Modelo Whisper (small/medium/large-v3)')
    a = p.parse_args()
    if not a.audio.is_file(): p.error('No existe ese archivo de audio')
    if not re.fullmatch(r'[a-zA-Z0-9_-]+',a.video_id): p.error('video-id invalido')

    import torch
    import whisperx
    device = 'cuda' if torch.cuda.is_available() else 'cpu'
    compute = 'float16' if device == 'cuda' else 'int8'
    print('Dispositivo:',device,'/ modelo:',a.model)
    audio = whisperx.load_audio(str(a.audio))
    model = whisperx.load_model(a.model, device, compute_type=compute)
    transcribed = model.transcribe(audio, batch_size=8 if device == 'cuda' else 2)
    language = transcribed.get('language','en')
    align_model, metadata = whisperx.load_align_model(language_code=language, device=device)
    aligned = whisperx.align(transcribed['segments'], align_model, metadata, audio, device,
                             return_char_alignments=False)
    lines=[]
    for segment in aligned.get('segments',[]):
        words=[]
        for w in segment.get('words',[]):
            start=w.get('start'); end=w.get('end'); text=str(w.get('word','')).strip()
            if not text or not isinstance(start,(int,float)) or not isinstance(end,(int,float)) or end<=start: continue
            words.append({'start':round(float(start),3),'end':round(float(end),3),'text':text})
        if words: lines.append({'words':words})
    if not lines: raise SystemExit('No se generaron marcas de tiempo por palabra. Prueba con otro archivo/modelo.')
    a.output_dir.mkdir(parents=True,exist_ok=True)
    out=a.output_dir/f'{a.video_id}.json'
    out.write_text(json.dumps({'format':'auralis-word-sync-v1','lines':lines},ensure_ascii=False,indent=2),encoding='utf-8')
    print('Guardado:',out,'-',sum(len(x['words']) for x in lines),'palabras alineadas')
    print('Reinicia Auralis para leer el archivo.')
    print('La alineacion es estimada: verifica el resultado, especialmente en canciones con coros.')

if __name__ == '__main__': main()
