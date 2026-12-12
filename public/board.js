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

  const button = el('button', item.applications_open ? 'Apply' : 'Applications closed');
  button.type = 'button';
  button.setAttribute('aria-label', `${item.applications_open ? 'Apply to' : 'Applications closed for'} ${item.title}`);
  button.disabled = !item.applications_open;
  button.addEventListener('click', () => openApply(item, button));
  card.appendChild(button);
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

document.getElementById('cancel').addEventListener('click', () => els.dialog.close());
els.dialog.addEventListener('close', () => { if (lastTrigger) lastTrigger.focus(); });
els.filters.addEventListener('submit', (event) => { event.preventDefault(); loadPage(1); });
document.getElementById('clear').addEventListener('click', () => { els.filters.reset(); loadPage(1); });
els.more.addEventListener('click', () => loadPage(page + 1));
loadPage(1);
