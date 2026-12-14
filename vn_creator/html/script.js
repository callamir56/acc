const app = document.getElementById('app');
const catList = document.getElementById('catList');
const controls = document.getElementById('controls');
const spawn = document.getElementById('spawn');
const cityGrid = document.getElementById('cityGrid');
const teleportBtn = document.getElementById('teleportBtn');
const rules = document.getElementById('rules');
const contractArticles = document.getElementById('contractArticles');
const rulesCheck = document.getElementById('rulesCheck');
const rulesStartBtn = document.getElementById('rulesStartBtn');
const playerSign = document.getElementById('playerSign');
const serverSign = document.getElementById('serverSign');

let selectedCity = null;
let spawnBusy = false;
let rulesBusy = false;
let isSaving = false;
let playerSignName = '';

function setSavingState(saving) {
    isSaving = saving === true;
    const saveButton = document.getElementById('saveBtn');
    const saveLabel = saveButton && saveButton.querySelector('.save-label');
    if (saveButton) saveButton.disabled = isSaving;
    if (saveLabel) saveLabel.textContent = isSaving ? 'Saving…' : 'Save character';
    document.querySelectorAll('.gbtn, #randomizeBtn, #cancelBtn, .slider input[type="range"]').forEach((control) => {
        control.disabled = isSaving;
    });
}


const CATEGORY_ICONS = {
    basics: '<svg viewBox="0 0 24 24" aria-hidden="true"><circle cx="12" cy="8" r="3.5"/><path d="M5 20a7 7 0 0 1 14 0"/></svg>',
    face: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 3.5c-4.2 0-7 3.3-7 8.2 0 5.2 3.2 8.8 7 8.8s7-3.6 7-8.8c0-4.9-2.8-8.2-7-8.2Z"/><path d="M9 11h.01M15 11h.01M9.5 16c1.5 1.2 3.5 1.2 5 0"/></svg>',
    skin: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="m12 3 1.5 5.5L19 10l-5.5 1.5L12 17l-1.5-5.5L5 10l5.5-1.5L12 3Z"/><path d="m19 16 .7 2.3L22 19l-2.3.7L19 22l-.7-2.3L16 19l2.3-.7L19 16Z"/></svg>',
    hair: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 20c0-7 1-12 7-16 5 4 7 9 7 16M5 12c3-1 5-3 7-6M19 13c-3-1-5-3-7-7"/></svg>',
    facial: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 9c1-4 3.5-6 7-6s6 2 7 6M7 12h.01M17 12h.01M8 16c1 3 2.4 4.5 4 4.5s3-1.5 4-4.5"/></svg>',
    makeup: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="m4 20 9-9M12 4l1 3 3 1-3 1-1 3-1-3-3-1 3-1 1-3ZM18 13l.7 2.3L21 16l-2.3.7L18 19l-.7-2.3L15 16l2.3-.7L18 13Z"/></svg>',
    body: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M8 4 4.5 7 7 11l2-1v10h6V10l2 1 2.5-4L16 4c-1 1-2.2 1.5-4 1.5S9 5 8 4Z"/></svg>',
    top: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="m8 4-5 3 2 5 3-1v9h8v-9l3 1 2-5-5-3c-1 1-2.3 1.5-4 1.5S9 5 8 4Z"/></svg>',
    bottom: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M6 3h12l-1 18h-4l-1-8-1 8H7L6 3Z"/><path d="M6 8h12"/></svg>',
    accessory: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M3 9h7l2 2 2-2h7v7h-7l-2-2-2 2H3V9Z"/><path d="M10 11h4"/></svg>'
};

const CATEGORIES = [
    { key: 'base',      label: 'Basics',        ico: 'basics',   match: (n) => ['sex','mom','dad'].includes(n) },
    { key: 'face',      label: 'Face shape',    ico: 'face',     match: (n) => /^(face|nose|cheek|jaw|chin|eye|lips|brow|neck|chin)/.test(n) },
    { key: 'skin',      label: 'Skin details',  ico: 'skin',     match: (n) => /^(skin|complexion|blemish|sun|freckle|mole|age)/.test(n) },
    { key: 'hair',      label: 'Hair',          ico: 'hair',     match: (n) => /^hair/.test(n) },
    { key: 'facial',    label: 'Facial hair',   ico: 'facial',   match: (n) => /^(beard|eyebrow)/.test(n) },
    { key: 'makeup',    label: 'Makeup',        ico: 'makeup',   match: (n) => /^(makeup|blush|lipstick|eyes)/.test(n) && !/^(eyes)/.test(n) },
    { key: 'body',      label: 'Body',          ico: 'body',     match: (n) => /^(chest|bodyb|arms)/.test(n) },
    { key: 'top',       label: 'Upper outfit',  ico: 'top',      match: (n) => /^(tshirt|torso|decals)/.test(n) },
    { key: 'bottom',    label: 'Lower outfit',  ico: 'bottom',   match: (n) => /^(pants|shoes)/.test(n) },
    { key: 'accessory', label: 'Accessories',   ico: 'accessory',match: (n) => /^(mask|bproof|chain|helmet|glasses|ears|watch|bracelet|bag)/.test(n) },
];

let items = [];      
let currentCat = 'base';
let activeValues = {};

window.addEventListener('message', (event) => {
    const d = event.data || {};
    switch (d.action) {
        case 'open':
            setSavingState(false);
            app.classList.remove('hidden');
            // First-time players must save — hide cancel
            if (d.firstTime) {
                const cancel = document.getElementById('cancelBtn');
                if (cancel) cancel.style.display = 'none';
            } else {
                const cancel = document.getElementById('cancelBtn');
                if (cancel) cancel.style.display = '';
            }
            break;
        case 'close':
            app.classList.add('hidden');
            break;
        case 'setup':
            items = d.items || [];
            activeValues = {};
            for (const it of items) activeValues[it.name] = it.value;
            buildCategories();
            selectCategory(currentCat);
            if (d.firstTime) {
                const cancel = document.getElementById('cancelBtn');
                if (cancel) cancel.style.display = 'none';
            }
            break;
        case 'saving':
            setSavingState(d.value === true);
            break;
        case 'randomized':
            for (const [name, val] of Object.entries(d.skin || {})) {
                activeValues[name] = val;
            }
            syncSliders();
            break;
        case 'gender':
            document.querySelectorAll('.gbtn').forEach(b => b.classList.toggle('active', b.dataset.gender === d.gender));
            break;
        case 'openSpawn':
            app.classList.add('hidden');
            spawn.classList.remove('hidden');
            renderCities(d.cities || []);
            break;
        case 'closeSpawn':
            spawn.classList.add('hidden');
            selectedCity = null;
            spawnBusy = false;
            break;
        case 'openRules':
            app.classList.add('hidden');
            spawn.classList.add('hidden');
            rules.classList.remove('hidden');
            renderRules(d.rules || {});
            break;
        case 'closeRules':
            rules.classList.add('hidden');
            rulesBusy = false;
            if (rulesCheck) rulesCheck.checked = false;
            if (rulesStartBtn) rulesStartBtn.disabled = true;
            if (playerSign) playerSign.classList.remove('shown');
            break;
    }
});


function buildCategories() {
    catList.innerHTML = '';
    CATEGORIES.forEach((cat, idx) => {
        const li = document.createElement('li');
        li.dataset.cat = cat.key;
        if (idx === 0) li.classList.add('active');
        li.innerHTML = `<span class="ico">${CATEGORY_ICONS[cat.ico] || ''}</span><span>${cat.label}</span>`;
        li.addEventListener('click', () => selectCategory(cat.key));
        catList.appendChild(li);
    });
    currentCat = CATEGORIES[0].key;
}

function selectCategory(key) {
    currentCat = key;
    document.querySelectorAll('.cats li').forEach(li => li.classList.toggle('active', li.dataset.cat === key));
    renderControls();
}

function renderControls() {
    const cat = CATEGORIES.find(c => c.key === currentCat);
    const filtered = items.filter(it => cat.match(it.name));

    if (filtered.length === 0) {
        controls.innerHTML = `<div class="empty-cat">No options in this category.</div>`;
        return;
    }

    controls.innerHTML = '';
    for (const it of filtered) {
        controls.appendChild(buildSlider(it));
    }
}

function buildSlider(it) {
    const wrap = document.createElement('div');
    wrap.className = 'slider';

    const top = document.createElement('div');
    top.className = 'top';
    const label = document.createElement('label');
    label.textContent = it.label || it.name;
    const val = document.createElement('span');
    val.className = 'val';
    val.textContent = activeValues[it.name] ?? it.value;
    top.appendChild(label);
    top.appendChild(val);
    wrap.appendChild(top);

    const max = Math.max(1, Number(it.max) || 1);
    const input = document.createElement('input');
    input.type = 'range';
    input.min = 0;
    input.max = max;
    input.step = 1;
    input.name = it.name;
    input.value = activeValues[it.name] ?? it.value ?? 0;

    input.addEventListener('input', () => {
        const v = Number(input.value);
        activeValues[it.name] = v;
        val.textContent = v;
        fetch(`https://${GetParentResourceName()}/jade_change`, {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ name: it.name, value: v })
        });
    });

    wrap.appendChild(input);
    return wrap;
}

function syncSliders() {
    document.querySelectorAll('.slider').forEach((wrap) => {
        const input = wrap.querySelector('input[type=range]');
        const val = wrap.querySelector('.val');
        if (input && input.dataset) {
            const name = input.name;
            if (name in activeValues) {
                input.value = activeValues[name];
                val.textContent = activeValues[name];
            }
        }
    });
}


const cameraHitbox = document.getElementById('cameraHitbox');
let cameraPointerId = null;
let cameraDragButton = null;
let previousPointer = null;
let queuedCameraDelta = { yaw: 0, pitch: 0 };
let cameraFramePending = false;

if (cameraHitbox) {
    cameraHitbox.addEventListener('contextmenu', (event) => event.preventDefault());
    cameraHitbox.addEventListener('wheel', (event) => {
        event.preventDefault();
        if (isSaving) return;
        nui('jade_camera_zoom', { delta: event.deltaY }).catch(() => {});
    }, { passive: false });

    cameraHitbox.addEventListener('pointerdown', (event) => {
        if (isSaving || (event.button !== 0 && event.button !== 2)) return;
        event.preventDefault();
        cameraPointerId = event.pointerId;
        cameraDragButton = event.button;
        previousPointer = { x: event.clientX, y: event.clientY };
        cameraHitbox.classList.add('dragging');
        cameraHitbox.setPointerCapture(event.pointerId);
    });

    cameraHitbox.addEventListener('pointermove', (event) => {
        if (event.pointerId !== cameraPointerId || !previousPointer || isSaving) return;
        const dx = event.clientX - previousPointer.x;
        const dy = event.clientY - previousPointer.y;
        previousPointer = { x: event.clientX, y: event.clientY };
        if (cameraDragButton === 0) queuedCameraDelta.yaw += dx;
        if (cameraDragButton === 2) queuedCameraDelta.pitch += dy;
        if (cameraFramePending) return;
        cameraFramePending = true;
        requestAnimationFrame(() => {
            cameraFramePending = false;
            const delta = queuedCameraDelta;
            queuedCameraDelta = { yaw: 0, pitch: 0 };
            if (delta.yaw || delta.pitch) nui('jade_camera_drag', delta).catch(() => {});
        });
    });

    const endCameraDrag = (event) => {
        if (event.pointerId !== cameraPointerId) return;
        cameraPointerId = null;
        cameraDragButton = null;
        previousPointer = null;
        cameraHitbox.classList.remove('dragging');
    };
    cameraHitbox.addEventListener('pointerup', endCameraDrag);
    cameraHitbox.addEventListener('pointercancel', endCameraDrag);
    cameraHitbox.addEventListener('lostpointercapture', endCameraDrag);
}


document.querySelectorAll('.gbtn').forEach(btn => {
    btn.addEventListener('click', () => {
        document.querySelectorAll('.gbtn').forEach(b => b.classList.toggle('active', b === btn));
        fetch(`https://${GetParentResourceName()}/jade_gender`, {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ gender: btn.dataset.gender })
        });
    });
});

document.getElementById('randomizeBtn').addEventListener('click', () => {
    fetch(`https://${GetParentResourceName()}/jade_randomize`, {
        method: 'POST', headers: { 'Content-Type': 'application/json' }, body: '{}'
    });
});

document.getElementById('saveBtn').addEventListener('click', () => {
    fetch(`https://${GetParentResourceName()}/jade_save`, {
        method: 'POST', headers: { 'Content-Type': 'application/json' }, body: '{}'
    });
});

document.getElementById('cancelBtn').addEventListener('click', () => {
    fetch(`https://${GetParentResourceName()}/jade_cancel`, {
        method: 'POST', headers: { 'Content-Type': 'application/json' }, body: '{}'
    });
});

function nui(name, payload) {
    return fetch(`https://${GetParentResourceName()}/${name}`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(payload || {})
    });
}

function renderCities(cities) {
    cityGrid.innerHTML = '';
    selectedCity = null;
    spawnBusy = false;
    teleportBtn.disabled = true;

    cities.forEach((city) => {
        const card = document.createElement('article');
        card.className = 'city-card';
        card.dataset.id = city.id;
        const photo = String(city.image || '').replace(/\\/g, '/').replace(/"/g, '');
        card.innerHTML = `
            <div class="city-photo" style="background-image:url('${photo}')"></div>
            <div class="meta">
                <p class="city-kicker">SAN ANDREAS</p>
                <h2>${city.name}</h2>
                <p class="tagline">${city.tagline || ''}</p>
                <button class="city-tp" type="button">Teleport</button>
            </div>
        `;

        card.addEventListener('click', (event) => {
            if (event.target.closest('.city-tp')) return;
            selectCity(city, card);
        });

        card.querySelector('.city-tp').addEventListener('click', (event) => {
            event.stopPropagation();
            selectCity(city, card);
            doTeleport();
        });

        cityGrid.appendChild(card);
    });
}

function selectCity(city, card) {
    selectedCity = city;
    document.querySelectorAll('.city-card').forEach((el) => el.classList.toggle('selected', el === card));
    teleportBtn.disabled = spawnBusy;
}

function doTeleport() {
    if (!selectedCity || spawnBusy) return;
    spawnBusy = true;
    teleportBtn.disabled = true;
    nui('jade_spawn', { id: selectedCity.id }).catch(() => {
        spawnBusy = false;
        teleportBtn.disabled = !selectedCity;
    });
}

teleportBtn.addEventListener('click', doTeleport);

function renderRules(data) {
    rulesBusy = false;
    playerSignName = data.playerName || '';
    document.getElementById('rulesBrand').textContent = data.brand || 'VALERIAN';
    document.getElementById('rulesKicker').textContent = data.kicker || 'قرارداد شهروندی';
    document.getElementById('rulesTitle').textContent = data.title || 'قرارداد قوانین سرور';
    document.getElementById('rulesSubtitle').textContent = data.subtitle || '';
    document.getElementById('rulesCheckLabel').textContent = data.checkboxLabel || 'من قوانین را مطالعه کردم و می‌پذیرم';
    document.getElementById('serverSignTitle').textContent = data.serverSignTitle || 'امضا سرور';
    document.getElementById('playerSignTitle').textContent = data.playerSignTitle || 'امضا بازیکن';
    rulesStartBtn.textContent = data.startLabel || 'Start';
    serverSign.textContent = data.serverSignature || 'Valerian';
    serverSign.classList.add('shown');
    playerSign.textContent = playerSignName;
    playerSign.classList.remove('shown');
    rulesCheck.checked = false;
    rulesStartBtn.disabled = true;

    contractArticles.innerHTML = '';
    const lines = data.texts || [];
    for (let i = 0; i < 30; i++) {
        const li = document.createElement('li');
        const num = document.createElement('span');
        num.className = 'num';
        num.textContent = String(i + 1).padStart(2, '0');
        const body = document.createElement('span');
        body.textContent = lines[i] || '';
        li.appendChild(num);
        li.appendChild(body);
        contractArticles.appendChild(li);
    }
}

rulesCheck.addEventListener('change', () => {
    rulesStartBtn.disabled = !rulesCheck.checked || rulesBusy;
});

rulesStartBtn.addEventListener('click', () => {
    if (rulesBusy || !rulesCheck.checked) return;
    rulesBusy = true;
    rulesStartBtn.disabled = true;
    playerSign.textContent = playerSignName;
    playerSign.classList.add('shown');
    setTimeout(() => {
        nui('jade_rules_accept', {}).catch(() => {
            rulesBusy = false;
            rulesStartBtn.disabled = !rulesCheck.checked;
        });
    }, 850);
});

document.addEventListener('dragstart', (event) => event.preventDefault());
document.addEventListener('contextmenu', (event) => event.preventDefault());
