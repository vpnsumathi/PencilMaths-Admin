'use client';

import { useEffect, useRef, useState } from 'react';
import type { PDFPageProxy } from 'pdfjs-dist';
import ui from '@/components/ui.module.css';
import styles from './question-bank.module.css';

// Shows the worksheet PDF's pages as pictures beside the questions, so the reviewer can check each answer.
// Drawn with pdf.js (like the marking page), because the app's security headers stop pages being shown in a frame.
export function PdfPages({ url, title }: { url: string; title: string }) {
  const holder = useRef<HTMLDivElement>(null);
  const canvases = useRef<(HTMLCanvasElement | null)[]>([]);
  const [pages, setPages] = useState<PDFPageProxy[]>([]);
  const [status, setStatus] = useState<'loading' | 'ready' | 'failed'>('loading');
  const [problem, setProblem] = useState('');

  useEffect(() => {
    let cancelled = false;
    (async () => {
      try {
        const res = await fetch(url);
        if (!res.ok) throw new Error((await res.text().catch(() => '')) || `download ${res.status}`);
        const bytes = new Uint8Array(await res.arrayBuffer());
        // The "legacy" build adds what older browsers (e.g. an older iPad) are missing.
        const pdfjs = await import('pdfjs-dist/legacy/build/pdf.mjs');
        pdfjs.GlobalWorkerOptions.workerSrc = new URL('pdfjs-dist/legacy/build/pdf.worker.min.mjs', import.meta.url).toString();
        const doc = await pdfjs.getDocument({ data: bytes }).promise;
        const list: PDFPageProxy[] = [];
        for (let i = 1; i <= doc.numPages; i++) list.push(await doc.getPage(i));
        if (cancelled) return;
        setPages(list);
        setStatus('ready');
      } catch (e) {
        console.error('worksheet review: could not open the PDF', e);
        if (!cancelled) { setProblem(e instanceof Error ? e.message : ''); setStatus('failed'); }
      }
    })();
    return () => { cancelled = true; };
  }, [url]);

  // Draw each page to the width of the panel, sharp on high-resolution screens.
  useEffect(() => {
    if (status !== 'ready' || !holder.current) return;
    let cancelled = false;
    const width = holder.current.clientWidth;
    const dpr = Math.min(window.devicePixelRatio || 1, 2);
    (async () => {
      for (let i = 0; i < pages.length && !cancelled; i++) {
        const canvas = canvases.current[i];
        if (!canvas) continue;
        const base = pages[i].getViewport({ scale: 1 });
        const viewport = pages[i].getViewport({ scale: (width / base.width) * dpr });
        canvas.width = Math.floor(viewport.width);
        canvas.height = Math.floor(viewport.height);
        await pages[i].render({ canvas, canvasContext: canvas.getContext('2d')!, viewport }).promise.catch(() => {});
      }
    })();
    return () => { cancelled = true; };
  }, [status, pages]);

  return (
    <div ref={holder} className={styles.pdfPages}>
      <p className={ui.muted}>
        {title} · <a href={url} target="_blank" rel="noreferrer" className={ui.link}>Open the PDF in a new tab</a>
      </p>
      {status === 'loading' && <p className={ui.muted}>Opening the PDF…</p>}
      {status === 'failed' && <p className={`${ui.alert} ${ui.alertError}`}>Could not show the PDF. {problem}</p>}
      {pages.map((_, i) => (
        <canvas key={i} ref={(el) => { canvases.current[i] = el; }} className={styles.page} aria-label={`Page ${i + 1}`} />
      ))}
    </div>
  );
}
