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
    document.querySelectorAll('.gbtn, .cm, .rot, #randomizeBtn, #cancelBtn, .slider input[type="range"]').forEach((control) => {
        control.disabled = isSaving;
    });
}


const CATEGORIES = [
    { key: 'base',      label: 'Basics',            ico: '◉', match: (n) => ['sex','mom','dad'].includes(n) },
    { key: 'face',      label: 'Face shape',        ico: '◐', match: (n) => /^(face|nose|cheek|jaw|chin|eye|lips|brow|neck|chin)/.test(n) },
    { key: 'skin',      label: 'Skin details',      ico: '◒', match: (n) => /^(skin|complexion|blemish|sun|freckle|mole|age)/.test(n) },
    { key: 'hair',      label: 'Hair',              ico: '♆', match: (n) => /^hair/.test(n) },
    { key: 'facial',    label: 'Facial hair',       ico: '▤', match: (n) => /^(beard|eyebrow)/.test(n) },
    { key: 'makeup',    label: 'Makeup',            ico: '✦', match: (n) => /^(makeup|blush|lipstick|eyes)/.test(n) && !/^(eyes)/.test(n) },
    { key: 'body',      label: 'Body',              ico: '◬', match: (n) => /^(chest|bodyb|arms)/.test(n) },
    { key: 'top',       label: 'Upper outfit',      ico: '▱', match: (n) => /^(tshirt|torso|decals)/.test(n) },
    { key: 'bottom',    label: 'Lower outfit',      ico: '⌁', match: (n) => /^(pants|shoes)/.test(n) },
    { key: 'accessory', label: 'Accessories',       ico: '✧', match: (n) => /^(mask|bproof|chain|helmet|glasses|ears|watch|bracelet|bag)/.test(n) },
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
        li.innerHTML = `<span class="ico">${cat.ico}</span>${cat.label}`;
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


document.querySelectorAll('.cm').forEach(btn => {
    btn.addEventListener('click', () => {
        document.querySelectorAll('.cm').forEach(b => b.classList.toggle('active', b === btn));
        fetch(`https://${GetParentResourceName()}/jade_camera`, {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ mode: btn.dataset.mode })
        });
    });
});

document.getElementById('rotLeft').addEventListener('click', () => {
    fetch(`https://${GetParentResourceName()}/jade_rotate`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ dir: 'left' })
    });
});

document.getElementById('rotRight').addEventListener('click', () => {
    fetch(`https://${GetParentResourceName()}/jade_rotate`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ dir: 'right' })
    });
});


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
