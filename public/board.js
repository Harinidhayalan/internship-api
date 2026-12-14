/* Front end wired to the API. Served by Express (express.static('public')) so the page and
   the API share one origin and no CORS setup is needed. All text from the API goes in with
   textContent, never innerHTML. */
'use strict';

const API = '/api/internships';
const PAGE_SIZE = 10;
const els = {
  filters: document.getElementById('filters'),
  status: document.getElementById('status'),
  list: document.getElementById('list'),
  more: document.getElementById('more'),
  dialog: document.getElementById('apply'),
  details: document.getElementById('details'),
  detailsTitle: document.getElementById('details-title'),
  detailsList: document.getElementById('details-list'),
  detailsApply: document.getElementById('details-apply'),
  title: document.getElementById('apply-title'),
  form: document.getElementById('apply-form'),
  formStatus: document.getElementById('form-status'),
  send: document.getElementById('send'),
};
const FIELDS = ['name', 'email', 'portfolio_url', 'message'];
let page = 1;
let shown = 0;
let requestId = 0;
let lastTrigger = null;

function el(tag, text, className) {
  const node = document.createElement(tag);
  if (text !== undefined) node.textContent = text;
  if (className) node.className = className;
  return node;
}

function currentQuery(n) {
  const params = new URLSearchParams({ page: String(n), pageSize: String(PAGE_SIZE) });
  for (const key of ['q', 'domain', 'mode']) {
    const value = els.filters.elements[key].value.trim();
    if (value) params.set(key, value);
  }
  return params.toString();
}

function renderCard(item) {
  const card = el('li', undefined, 'card');
  card.appendChild(el('h2', item.title));
  card.appendChild(el('p', `${item.domain} · ${item.mode} · ${item.location}`));
  card.appendChild(el('p', `Skills: ${item.skills.join(', ')}`));
  card.appendChild(el('p', `Openings: ${item.openings}`));

  const actions = el('div', undefined, 'actions');

  const detailsButton = el('button', 'Details');
  detailsButton.type = 'button';
  detailsButton.setAttribute('aria-label', `Details for ${item.title}`);
  detailsButton.addEventListener('click', () => openDetails(item, detailsButton));
  actions.appendChild(detailsButton);

  const applyButton = el('button', item.applications_open ? 'Apply' : 'Applications closed', 'primary');
  applyButton.type = 'button';
  applyButton.setAttribute('aria-label', `${item.applications_open ? 'Apply to' : 'Applications closed for'} ${item.title}`);
  applyButton.disabled = !item.applications_open;
  applyButton.addEventListener('click', () => openApply(item, applyButton));
  actions.appendChild(applyButton);

  card.appendChild(actions);
  return card;
}

function showError(n) {
  els.status.textContent = 'We could not load internships. ';
  const retry = el('button', 'Retry');
  retry.type = 'button';
  retry.addEventListener('click', () => loadPage(n));
  els.status.appendChild(retry);
}

async function loadPage(n) {
  const mine = ++requestId;
  const hadFocusOnMore = document.activeElement === els.more;
  const before = els.list.querySelectorAll('.card').length;
  els.list.setAttribute('aria-busy', 'true');
  els.status.textContent = 'Loading internships...';
  els.more.hidden = true;
  try {
    const { status, body } = await Net.fetchJson(`${API}?${currentQuery(n)}`);
    if (mine !== requestId) return; // a newer request replaced this one
    if (status !== 200) throw new Error(body?.error?.message || `HTTP ${status}`);

    if (n === 1) { els.list.replaceChildren(); shown = 0; }
    const { data, pagination } = body;
    for (const item of data) els.list.appendChild(renderCard(item));
    shown += data.length;
    page = n;

    if (pagination.total === 0) {
      const empty = el('li', 'No internships match your search. ', 'empty');
      const back = el('button', 'Show all internships');
      back.type = 'button';
      back.addEventListener('click', () => { els.filters.reset(); loadPage(1); });
      empty.appendChild(back);
      els.list.appendChild(empty);
      els.status.textContent = '';
    } else {
      els.status.textContent = `Showing ${shown} of ${pagination.total}`;
    }
    els.more.hidden = page >= pagination.totalPages;
    // Keyboard users: the button they pressed may now be hidden, so move focus to the first new card.
    if (hadFocusOnMore && n > 1) {
      const firstNew = els.list.querySelectorAll('.card')[before];
      if (firstNew) firstNew.querySelector('button').focus();
    }
  } catch (error) {
    if (mine !== requestId) return;
    showError(n);
  } finally {
    if (mine === requestId) els.list.setAttribute('aria-busy', 'false');
  }
}

function showFieldErrors(errors) {
  for (const field of FIELDS) {
    const p = document.getElementById(`${field}-error`);
    const input = document.getElementById(field);
    p.hidden = !errors[field];
    p.textContent = errors[field] || '';
    input.setAttribute('aria-invalid', errors[field] ? 'true' : 'false');
  }
}

function focusFirstError(errors) {
  const first = FIELDS.find((field) => errors[field]);
  if (first) document.getElementById(first).focus();
}

function openApply(item, trigger) {
  lastTrigger = trigger;
  els.form.reset();
  showFieldErrors({});
  els.formStatus.textContent = '';
  els.form.elements.internship_id.value = item.id;
  els.title.textContent = `Apply: ${item.title}`;
  els.dialog.showModal();
}

els.form.addEventListener('submit', async (event) => {
  event.preventDefault();
  const data = Object.fromEntries(new FormData(els.form));
  const check = ApplyRules.validateApplication(data);
  showFieldErrors(check.errors);
  els.formStatus.textContent = '';
  if (!check.ok) { focusFirstError(check.errors); return; }

  els.send.disabled = true; // no double submits
  try {
    const payload = {
      name: check.clean.name,
      email: check.clean.email,
      portfolio_url: check.clean.portfolio_url,
      message: check.clean.message,
    };
    // retries: 0 so one click can never send two applications
    const { status, body } = await Net.fetchJson(`${API}/${encodeURIComponent(data.internship_id)}/applications`, {
      retries: 0,
      init: { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(payload) },
    });
    if (status === 201) {
      els.dialog.close();
      els.status.textContent = 'Application sent. Thank you!';
    } else if (status === 400 && body?.error?.details) {
      const errors = {};
      for (const d of body.error.details) errors[d.field] = d.message;
      showFieldErrors(errors);
      focusFirstError(errors);
    } else {
      els.formStatus.textContent = body?.error?.message || 'Something went wrong. Please try again.';
    }
  } catch (error) {
    els.formStatus.textContent = 'Please try again.';
  } finally {
    els.send.disabled = false;
  }
});

function openDetails(item, trigger) {
  lastTrigger = trigger;
  els.detailsTitle.textContent = item.title;
  els.detailsList.replaceChildren();
  const rows = [
    ['Domain', item.domain],
    ['Work mode', item.mode],
    ['Location', item.location],
    ['Skills', item.skills.join(', ')],
    ['Openings', String(item.openings)],
    ['Applications', item.applications_open ? 'Open' : 'Closed'],
  ];
  for (const [label, value] of rows) {
    els.detailsList.appendChild(el('dt', label));
    els.detailsList.appendChild(el('dd', value));
  }
  els.detailsApply.disabled = !item.applications_open;
  els.detailsApply.onclick = () => { els.details.close(); openApply(item, trigger); };
  els.details.showModal();
}

// After a dialog closes, give focus back to the button that opened it (unless another dialog is open).
function restoreFocus() {
  if (document.querySelector('dialog[open]')) return;
  if (lastTrigger) lastTrigger.focus();
}

document.getElementById('cancel').addEventListener('click', () => els.dialog.close());
document.getElementById('details-close').addEventListener('click', () => els.details.close());
els.dialog.addEventListener('close', restoreFocus);
els.details.addEventListener('close', restoreFocus);
els.filters.addEventListener('submit', (event) => { event.preventDefault(); loadPage(1); });
document.getElementById('clear').addEventListener('click', () => { els.filters.reset(); loadPage(1); });
els.more.addEventListener('click', () => loadPage(page + 1));
loadPage(1);
