// Print the frontmost app's selected text.
// 1) Accessibility API (AXSelectedText): no clipboard involved.
// 2) Fallback for apps that do not expose it (Chromium, Electron, GPUI...):
//    send Cmd+C, read the clipboard, then restore every item it held before.
ObjC.import('AppKit');

function waitForModifierRelease() {
  // The hotkey's Ctrl/Option may still be held; Cmd+C would then become Ctrl+Opt+Cmd+C.
  const mask = $.NSEventModifierFlagControl | $.NSEventModifierFlagOption |
               $.NSEventModifierFlagShift | $.NSEventModifierFlagCommand;
  for (let i = 0; i < 100 && ($.NSEvent.modifierFlags & mask); i++) delay(0.01);
}

function run() {
  const se = Application('System Events');
  try {
    const proc = se.applicationProcesses.whose({ frontmost: true })[0];
    const focused = proc.attributes.byName('AXFocusedUIElement').value();
    const sel = focused.attributes.byName('AXSelectedText').value();
    if (sel && sel.length) return sel;
  } catch (e) {}

  const pb = $.NSPasteboard.generalPasteboard;
  const saved = [];
  const items = pb.pasteboardItems;
  for (let i = 0; i < items.count; i++) {
    const item = items.objectAtIndex(i);
    const copy = $.NSPasteboardItem.alloc.init;
    const types = item.types;
    for (let j = 0; j < types.count; j++) {
      const t = types.objectAtIndex(j);
      const d = item.dataForType(t);
      if (!d.isNil()) copy.setDataForType(d, t);
    }
    saved.push(copy);
  }

  waitForModifierRelease();
  const before = pb.changeCount;
  se.keystroke('c', { using: 'command down' });
  for (let i = 0; i < 40 && pb.changeCount === before; i++) delay(0.025);

  let text = '';
  if (pb.changeCount !== before) {
    const s = pb.stringForType($.NSPasteboardTypeString);
    if (!s.isNil()) text = ObjC.unwrap(s);
    pb.clearContents;
    if (saved.length) pb.writeObjects($(saved));
  }
  return text;
}
