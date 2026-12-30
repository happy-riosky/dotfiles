const viewport = document.querySelector('main');
const diagram = document.getElementById('diagram');
const status = document.getElementById('status');

async function png(svg, width, height) {
  const scale = Math.min(2, 4096 / Math.max(width, height));
  const canvas = document.createElement('canvas');
  canvas.width = Math.max(1, Math.round(width * scale));
  canvas.height = Math.max(1, Math.round(height * scale));
  const exportSvg = svg.cloneNode(true);
  exportSvg.style.width = `${canvas.width}px`;
  exportSvg.style.height = `${canvas.height}px`;
  const image = new Image();
  image.src = `data:image/svg+xml;charset=utf-8,${encodeURIComponent(new XMLSerializer().serializeToString(exportSvg))}`;
  await image.decode();
  const context = canvas.getContext('2d');
  context.fillStyle = 'white';
  context.fillRect(0, 0, canvas.width, canvas.height);
  context.drawImage(image, 0, 0, canvas.width, canvas.height);
  return new Promise((resolve, reject) => canvas.toBlob(blob => {
    if (blob) resolve(blob);
    else reject(new Error('Could not create PNG.'));
  }, 'image/png'));
}

async function render() {
  const code = new TextDecoder().decode(Uint8Array.from(atob(diagram.dataset.source), c => c.charCodeAt(0)));
  delete diagram.dataset.source;
  mermaid.initialize({ startOnLoad: false, theme: 'default', securityLevel: 'strict', suppressErrorRendering: true });
  const { svg: markup } = await mermaid.render('mermaid-local', code);
  diagram.innerHTML = markup;
  const svg = diagram.querySelector('svg');
  const box = svg.viewBox.baseVal;
  const bounds = svg.getBoundingClientRect();
  const width = box.width || bounds.width;
  const height = box.height || bounds.height;
  let scale, x, y;
  svg.style.maxWidth = 'none';
  svg.style.width = `${width}px`;
  svg.style.height = `${height}px`;
  const zoomLevel = document.getElementById('zoom-level');

  const download = document.getElementById('download');
  const copy = document.getElementById('copy');
  download.disabled = false;
  download.onclick = async () => {
    try {
      const url = URL.createObjectURL(await png(svg, width, height));
      const link = document.createElement('a');
      link.href = url;
      link.download = 'mermaid.png';
      link.click();
      setTimeout(() => URL.revokeObjectURL(url), 1000);
      status.textContent = 'PNG ready.';
    } catch (error) {
      status.textContent = `Download failed: ${error.message}`;
    }
  };
  copy.disabled = !navigator.clipboard?.write || !window.ClipboardItem;
  if (copy.disabled) copy.title = 'Clipboard images are unavailable in this browser; use Download PNG.';
  copy.onclick = async () => {
    try {
      await navigator.clipboard.write([new ClipboardItem({ 'image/png': png(svg, width, height) })]);
      status.textContent = 'Image copied.';
    } catch (error) {
      status.textContent = `Copy failed: ${error.message}`;
    }
  };

  function updateView() {
    diagram.style.transform = `translate(${x}px, ${y}px) scale(${scale})`;
    zoomLevel.textContent = `${Math.round(scale * 100)}%`;
  }

  function fit() {
    scale = Math.max(0.001, Math.min((viewport.clientWidth - 48) / width, (viewport.clientHeight - 48) / height));
    x = (viewport.clientWidth - width * scale) / 2;
    y = (viewport.clientHeight - height * scale) / 2;
    updateView();
  }

  function zoom(factor, clientX, clientY) {
    const frame = viewport.getBoundingClientRect();
    const anchorX = clientX == null ? frame.width / 2 : clientX - frame.left;
    const anchorY = clientY == null ? frame.height / 2 : clientY - frame.top;
    const next = Math.max(Math.min(scale, 0.01), Math.min(Math.max(scale, 16), scale * factor));
    const ratio = next / scale;
    x = anchorX + (x - anchorX) * ratio;
    y = anchorY + (y - anchorY) * ratio;
    scale = next;
    updateView();
  }

  document.getElementById('fit').onclick = fit;
  document.getElementById('out').onclick = () => zoom(0.8);
  document.getElementById('in').onclick = () => zoom(1.25);
  viewport.addEventListener('wheel', event => {
    if (!event.deltaY) return;
    event.preventDefault();
    zoom(event.deltaY < 0 ? 1.15 : 1 / 1.15, event.clientX, event.clientY);
  }, { passive: false });

  let drag;
  viewport.addEventListener('pointerdown', event => {
    if (event.button !== 0 || event.pointerType !== 'mouse') return;
    event.preventDefault();
    viewport.focus();
    viewport.setPointerCapture(event.pointerId);
    viewport.classList.add('dragging');
    drag = { pointerId: event.pointerId, left: x - event.clientX, top: y - event.clientY };
  });
  viewport.addEventListener('pointermove', event => {
    if (drag?.pointerId !== event.pointerId) return;
    x = drag.left + event.clientX;
    y = drag.top + event.clientY;
    updateView();
  });
  viewport.addEventListener('lostpointercapture', event => {
    if (drag?.pointerId !== event.pointerId) return;
    drag = undefined;
    viewport.classList.remove('dragging');
  });
  viewport.addEventListener('keydown', event => {
    const step = { ArrowLeft: [40, 0], ArrowRight: [-40, 0], ArrowUp: [0, 40], ArrowDown: [0, -40] }[event.key];
    if (!step) return;
    event.preventDefault();
    x += step[0];
    y += step[1];
    updateView();
  });
  fit();
}

render().catch(error => { status.textContent = `Could not render diagram: ${error.message}`; });
