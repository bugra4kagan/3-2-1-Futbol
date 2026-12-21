// Keep sign-in form state intact while reading the bundled, offline policy.
export function openLegalDocument(event: React.MouseEvent<HTMLAnchorElement>) {
  event.preventDefault();
  event.stopPropagation();
  const dialog = document.createElement('dialog');
  dialog.style.cssText = 'margin:auto;width:94vw;height:85vh;padding:12px;background:#0c2432;color:white;border-radius:16px';
  const close = document.createElement('button');
  close.textContent = 'Kapat ×';
  close.style.cssText = 'min-height:44px;padding:8px 16px';
  close.onclick = () => {
    if (typeof dialog.close === 'function') dialog.close();
    else dialog.remove();
  };
  const frame = document.createElement('iframe');
  frame.title = event.currentTarget.textContent?.trim() || '3-2-1 Futbol';
  frame.src = event.currentTarget.href;
  frame.style.cssText = 'width:100%;height:calc(100% - 44px);border:none';
  dialog.append(close, frame);
  dialog.onclose = () => dialog.remove();
  document.body.appendChild(dialog);
  if (typeof dialog.showModal === 'function') dialog.showModal();
  else {
    // WKWebView on iOS 15.0–15.3 predates native dialog support.
    dialog.style.cssText += ';position:fixed;inset:0;display:block;z-index:2147483647';
    dialog.setAttribute('role', 'dialog');
    close.focus();
  }
}
