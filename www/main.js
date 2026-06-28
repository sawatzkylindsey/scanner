// This file is loaded directly in index.html with no bundler.
// The native bridge exposes every registered native plugin on
// window.Capacitor.Plugins (NOT Capacitor.registerPlugin, which only exists in
// the bundled @capacitor/core runtime). Our custom plugin is defined in
// AppDelegate.swift with jsName "UidNfc" and reads the raw tag UID via
// NFCTagReaderSession.
const { UidNfc } = Capacitor.Plugins;

// --- Demo "backend" -------------------------------------------------------
// You said security isn't a concern here, so this just checks the UID
// against a hardcoded list. Replace this with a real network call once
// you have a backend, e.g.:
//
//   async function checkAccess(uid) {
//     const res = await fetch('https://your-api.com/access/check', {
//       method: 'POST',
//       headers: { 'Content-Type': 'application/json' },
//       body: JSON.stringify({ uid }),
//     });
//     const { granted } = await res.json();
//     return granted;
//   }
const ALLOWED_IDS = [
  '04A0B1C2D3E4F5', // replace with your real tag UIDs
];

async function checkAccess(uid) {
  return ALLOWED_IDS.includes(uid);
}
// ---------------------------------------------------------------------------

const body = document.body;
const scanBtn = document.getElementById('scanBtn');
const dialLabel = document.getElementById('dialLabel');
const result = document.getElementById('result');
const resultStatus = document.getElementById('resultStatus');
const resultUid = document.getElementById('resultUid');
const logList = document.getElementById('logList');

let resetTimer = null;

function setState(state) {
  body.dataset.state = state;
}

// The plugin returns the UID as an array of bytes — turn it into the
// familiar hex string you saw in NFC Tools (e.g. "04A0B1C2D3E4F5").
function uidToHex(idBytes) {
  return idBytes.map((b) => b.toString(16).padStart(2, '0').toUpperCase()).join('');
}

function logScan(uid, granted) {
  const empty = logList.querySelector('.log-empty');
  if (empty) empty.remove();

  const item = document.createElement('li');
  item.className = 'log-item';
  const time = new Date().toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' });
  item.innerHTML = `
    <span class="log-item-uid">${uid}</span>
    <span class="log-item-meta">
      <span class="log-item-time">${time}</span>
      <span class="log-item-badge ${granted ? 'granted' : 'denied'}">${granted ? 'granted' : 'denied'}</span>
    </span>
  `;
  logList.prepend(item);
}

function showResult(uid, granted) {
  resultStatus.textContent = granted ? 'Access granted' : 'Access denied';
  resultUid.textContent = uid;
  result.hidden = false;
  setState(granted ? 'granted' : 'denied');
  logScan(uid, granted);

  resetTimer = setTimeout(() => {
    setState('idle');
    result.hidden = true;
    dialLabel.textContent = 'tap to scan';
  }, 2500);
}

async function handleScan() {
  if (resetTimer) clearTimeout(resetTimer);
  result.hidden = true;

  // TEMP DIAGNOSTIC: prove whether the native plugin is registered at all.
  if (!UidNfc) {
    setState('idle');
    dialLabel.textContent = 'NO PLUGIN: Capacitor.Plugins.UidNfc is undefined';
    return;
  }

  setState('scanning');
  dialLabel.textContent = 'scanning…';

  try {
    // Native side returns the UID already formatted as an uppercase hex
    // string (e.g. "04A0B1C2D3E4F5"), reading the raw tag serial number with
    // no NDEF requirement.
    const { uid } = await UidNfc.scan({
      alertMessage: 'Hold your tag near the top of the phone',
    });

    if (!uid) {
      dialLabel.textContent = 'could not read tag — tap to retry';
      setState('idle');
      return;
    }

    const granted = await checkAccess(uid);
    showResult(uid, granted);
  } catch (err) {
    // The user dismissing the system NFC sheet isn't a real failure.
    if (err?.code === 'CANCELED') {
      setState('idle');
      dialLabel.textContent = 'tap to scan';
      return;
    }
    console.error('NFC scan failed', err);
    setState('idle');
    // TEMP DIAGNOSTIC: show the real error instead of a generic message.
    const code = err?.code ? ` [${err.code}]` : '';
    dialLabel.textContent = `FAIL: ${err?.message || String(err)}${code}`;
  }
}

scanBtn.addEventListener('click', handleScan);

// Hide/disable scanning up front if this device has no NFC hardware at all.
UidNfc.isAvailable()
  .then(({ available }) => {
    if (!available) {
      dialLabel.textContent = 'NFC not supported on this device';
      scanBtn.disabled = true;
    }
  })
  .catch(() => {});
