// page.js - runs inside the film page, put there by browser.mjs: contact sheets and measuring. MIT licence.
(() => {
  const picture = async () => { const image = new Image(); image.src = window.frameData(); await image.decode(); return image; };
  let canvas, pen, options;

  window.__film = {
    // options: { count, cols, width }; the height of a field follows the shape of the film
    async sheet(o) { options = o; canvas = null; return true; },
    async add(index, t, label) {
      await window.renderAt(t);
      if (window.__contextLost) throw new Error('the graphics card dropped the picture (device lost)');
      const image = await picture(), { count, cols, width } = options, gap = 4, height = Math.round(width * image.naturalHeight / image.naturalWidth);
      if (!canvas) {
        const rows = Math.ceil(count / cols);
        canvas = document.createElement('canvas'); canvas.width = cols * (width + gap) + gap; canvas.height = rows * (height + gap) + gap;
        pen = canvas.getContext('2d'); pen.fillStyle = '#3a3a3a'; pen.fillRect(0, 0, canvas.width, canvas.height); pen.imageSmoothingQuality = 'high';
      }
      const x = gap + (index % cols) * (width + gap), y = gap + Math.floor(index / cols) * (height + gap), size = Math.max(11, Math.round(width / 26));
      pen.drawImage(image, x, y, width, height);
      pen.font = `600 ${size}px system-ui, sans-serif`; pen.textBaseline = 'middle';
      const w = pen.measureText(label).width;
      pen.fillStyle = 'rgba(0,0,0,.72)'; pen.fillRect(x, y, w + size, size * 1.6); pen.fillStyle = '#ffe9a8'; pen.fillText(label, x + size / 2, y + size * .84);
      return true;
    },
    finish: () => canvas.toDataURL('image/jpeg', .9),

    // Draws the frames from..to small and gives numbers for each: mean brightness (0 to 255), nearly black and burnt out parts in percent,
    // and the mean change against the frame before (blurred, so that noise does not count as movement).
    async measure(from, to, fps) {
      const w = 54, h = 96, small = window.__small ||= Object.assign(document.createElement('canvas'), { width: w, height: h });
      const area = small.getContext('2d', { willReadFrequently: true }), rows = []; area.imageSmoothingQuality = 'high'; area.filter = 'blur(1px)';
      for (let f = from; f <= to; f++) {
        await window.renderAt(f / fps);
        if (window.__contextLost) throw new Error('the graphics card dropped the picture (device lost)');
        area.drawImage(await picture(), 0, 0, w, h);
        const d = area.getImageData(0, 0, w, h).data, now = new Float32Array(w * h), last = window.__last; let sum = 0, dark = 0, burnt = 0, change = 0;
        for (let i = 0; i < now.length; i++) { const v = now[i] = .2126 * d[i * 4] + .7152 * d[i * 4 + 1] + .0722 * d[i * 4 + 2]; sum += v; dark += v < 16; burnt += v > 250; if (last) change += Math.abs(v - last[i]); }
        window.__last = now; const n = now.length;
        rows.push({ frame: f, light: +(sum / n).toFixed(2), dark: +(100 * dark / n).toFixed(1), burnt: +(100 * burnt / n).toFixed(1), change: +(change / n).toFixed(3) });
      }
      return rows;
    },
  };
})();
