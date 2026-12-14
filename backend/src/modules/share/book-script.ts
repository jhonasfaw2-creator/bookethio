/**
 * Quick booking on the web (the page behind a business's QR code). Served as its own file
 * from `/b/book.js` because the site's Content Security Policy (helmet's default
 * `script-src 'self'`) refuses inline scripts. Plain browser JavaScript, no build step.
 *
 * Steps: pick a service → a day and a free time → phone number and SMS code (and a name the
 * first time) → the booking is made and Chapa's page opens for the deposit. Everything else
 * (cancel, move, reviews, gifts) is in the app.
 */
export const BOOK_SCRIPT = String.raw`(() => {
  'use strict';
  const root = document.getElementById('book');
  if (!root) return;
  const providerId = root.dataset.provider;
  const $ = (id) => document.getElementById(id);
  const tz = 'Africa/Addis_Ababa';
  const dayFmt = new Intl.DateTimeFormat('en-GB', { timeZone: tz, weekday: 'short', day: 'numeric', month: 'short' });
  const timeFmt = new Intl.DateTimeFormat('en-US', { timeZone: tz, hour: 'numeric', minute: '2-digit' });
  const state = { service: null, slot: null, phone: '', token: null };

  const show = (id, on) => { $(id).hidden = !on; };
  const say = (id, text) => { const el = $(id); el.textContent = text || ''; el.hidden = !text; };
  const busy = (btn, on, label) => {
    btn.disabled = on;
    if (on) { btn.dataset.label = btn.textContent; btn.textContent = label; }
    else if (btn.dataset.label) btn.textContent = btn.dataset.label;
  };

  async function api(method, path, body, extra) {
    const headers = { accept: 'application/json' };
    if (body !== undefined) headers['content-type'] = 'application/json';
    if (state.token) headers.authorization = 'Bearer ' + state.token;
    Object.assign(headers, extra || {});
    let res;
    try {
      res = await fetch(path, { method, headers, body: body === undefined ? undefined : JSON.stringify(body) });
    } catch {
      throw new Error('No connection. Check your internet and try again.');
    }
    const data = await res.json().catch(() => ({}));
    if (!res.ok) throw new Error(data.error || 'Something went wrong. Please try again.');
    return data;
  }

  function chip(label, selected, onClick) {
    const b = document.createElement('button');
    b.type = 'button';
    b.className = 'chip';
    b.textContent = label;
    b.setAttribute('aria-pressed', String(selected));
    b.addEventListener('click', onClick);
    return b;
  }

  // ── 1. Service ──────────────────────────────────────────────
  document.querySelectorAll('[data-service]').forEach((row) => {
    row.addEventListener('click', () => {
      document.querySelectorAll('[data-service]').forEach((r) => r.setAttribute('aria-pressed', 'false'));
      row.setAttribute('aria-pressed', 'true');
      state.service = { id: row.dataset.service, name: row.dataset.name, deposit: row.dataset.deposit };
      state.slot = null;
      show('step-you', false);
      loadTimes();
    });
  });

  // ── 2. Day and time ─────────────────────────────────────────
  async function loadTimes() {
    show('step-time', true);
    $('days').replaceChildren();
    $('times').replaceChildren();
    say('time-msg', 'Finding free times…');
    $('step-time').scrollIntoView({ behavior: 'smooth', block: 'start' });
    let days;
    try {
      const data = await api('GET', '/providers/' + encodeURIComponent(providerId) +
        '/availability?days=14&serviceId=' + encodeURIComponent(state.service.id));
      days = data.days
        .map((d) => ({ date: d.date, slots: d.slots.filter((s) => s.available) }))
        .filter((d) => d.slots.length > 0);
    } catch (e) {
      say('time-msg', e.message);
      return;
    }
    if (days.length === 0) {
      say('time-msg', 'No free times in the next two weeks. Call the business, or try another service.');
      return;
    }
    say('time-msg', '');
    const pickDay = (i) => {
      $('days').replaceChildren(...days.map((d, j) =>
        chip(dayFmt.format(new Date(d.slots[0].start)), i === j, () => pickDay(j))));
      $('times').replaceChildren(...days[i].slots.map((s) =>
        chip(timeFmt.format(new Date(s.start)), state.slot && state.slot.start === s.start, () => {
          state.slot = s;
          pickDay(i);
          youStep();
        })));
    };
    pickDay(0);
  }

  // ── 3. Phone, code, name ────────────────────────────────────
  function youStep() {
    const when = dayFmt.format(new Date(state.slot.start)) + ' at ' + timeFmt.format(new Date(state.slot.start));
    $('summary').textContent = state.service.name + ' · ' + when;
    $('deposit-line').textContent = state.service.deposit
      ? 'You pay ' + state.service.deposit + ' now with Chapa (telebirr, CBE Birr or card). The rest at the business.'
      : 'Nothing to pay now. You pay at the business.';
    show('step-you', true);
    if (state.token) { show('phone-form', false); show('code-form', false); show('name-form', false); show('confirm-form', true); }
    else show('phone-form', true);
    $('step-you').scrollIntoView({ behavior: 'smooth', block: 'start' });
  }

  $('phone-form').addEventListener('submit', async (ev) => {
    ev.preventDefault();
    const btn = ev.submitter || $('phone-form').querySelector('button');
    state.phone = $('phone').value.trim();
    say('you-msg', '');
    busy(btn, true, 'Sending…');
    try {
      await api('POST', '/auth/otp/send', { phone: state.phone });
      show('phone-form', false);
      show('code-form', true);
      $('code').focus();
    } catch (e) { say('you-msg', e.message); }
    busy(btn, false);
  });

  $('code-form').addEventListener('submit', async (ev) => {
    ev.preventDefault();
    const btn = ev.submitter || $('code-form').querySelector('button');
    say('you-msg', '');
    busy(btn, true, 'Checking…');
    try {
      const auth = await api('POST', '/auth/otp/verify', { phone: state.phone, code: $('code').value.trim() });
      state.token = auth.tokens.accessToken;
      show('code-form', false);
      if (auth.user.name) await book(btn);
      else { show('name-form', true); $('name').focus(); }
    } catch (e) { say('you-msg', e.message); }
    busy(btn, false);
  });

  $('name-form').addEventListener('submit', async (ev) => {
    ev.preventDefault();
    const btn = ev.submitter || $('name-form').querySelector('button');
    say('you-msg', '');
    busy(btn, true, 'Booking…');
    try {
      const auth = await api('POST', '/auth/complete-profile',
        { phone: state.phone, accountType: 'CUSTOMER', name: $('name').value.trim() });
      state.token = auth.tokens.accessToken;
      show('name-form', false);
      await book(btn);
    } catch (e) { say('you-msg', e.message); }
    busy(btn, false);
  });

  $('confirm-form').addEventListener('submit', async (ev) => {
    ev.preventDefault();
    const btn = ev.submitter || $('confirm-form').querySelector('button');
    say('you-msg', '');
    busy(btn, true, 'Booking…');
    try { await book(btn); } catch (e) { say('you-msg', e.message); }
    busy(btn, false);
  });

  // ── 4. Book, then pay on Chapa's page ───────────────────────
  async function book() {
    const key = crypto.randomUUID ? crypto.randomUUID() : String(Date.now()) + Math.random();
    let booking;
    try {
      booking = await api('POST', '/bookings',
        { providerId, serviceId: state.service.id, scheduledAt: state.slot.start },
        { 'idempotency-key': key });
    } catch (e) {
      show('confirm-form', true);
      throw e;
    }
    if (booking.status === 'awaiting_payment') {
      const { methods } = await api('GET', '/payments/methods');
      if (!methods || methods.length === 0) throw new Error('Paying online is not switched on yet. Please call the business.');
      const method = methods.includes('chapa') ? 'chapa' : methods[0];
      const checkout = await api('POST', '/me/bookings/' + booking.id + '/pay', { method });
      window.location.assign(checkout.checkoutUrl);
      return;
    }
    done(booking);
  }

  function done(booking) {
    show('step-service', false);
    show('step-time', false);
    show('step-you', false);
    show('choice', false);
    $('done-title').textContent = booking.status === 'pending' ? 'Request sent' : "You're booked";
    $('done-text').textContent = booking.status === 'pending'
      ? 'The business will confirm, and we will text you.'
      : 'Show this code at the business. We will text you a reminder.';
    $('done-code').textContent = booking.reference;
    show('done', true);
    window.scrollTo({ top: 0, behavior: 'smooth' });
  }

  $('book-here').addEventListener('click', () => {
    $('step-service').scrollIntoView({ behavior: 'smooth', block: 'start' });
  });
})();
`;
