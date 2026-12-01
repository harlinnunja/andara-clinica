(() => {
  'use strict';

  const DAY_NAMES = ['domingo', 'lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado'];
  const DAY_SHORT = ['dom', 'lun', 'mar', 'mié', 'jue', 'vie', 'sáb'];
  const OPEN_DAYS = {
    'Cardiología': [1, 3, 5], 'Dermatología': [1, 4, 5],
    'Oftalmología': [2, 3, 6], 'Traumatología': [2, 4, 6],
    'Neurología': [2, 4, 5], 'Medicina interna': [1, 3, 6]
  };
  const BREEDS = {
    Perro: ['Mestizo', 'Raza no identificada', 'Labrador retriever', 'Golden retriever', 'Pastor alemán', 'Bulldog francés', 'Bulldog inglés', 'Poodle / Caniche', 'Beagle', 'Chihuahua', 'Shih tzu', 'Schnauzer', 'Yorkshire terrier', 'Dachshund / Salchicha', 'Boxer', 'Rottweiler', 'Pug / Carlino', 'Cocker spaniel', 'Husky siberiano', 'Otra raza'],
    Gato: ['Mestizo', 'Raza no identificada', 'Doméstico de pelo corto', 'Doméstico de pelo largo', 'Siamés', 'Persa', 'Maine coon', 'Bengalí', 'Ragdoll', 'British shorthair', 'Esfinge', 'Otra raza'],
    Ave: ['Periquito', 'Ninfa', 'Canario', 'Agapornis', 'Loro', 'Cacatúa', 'Cotorra', 'Ave doméstica no identificada', 'Otra especie de ave'],
    Roedor: ['Hámster', 'Cobaya / Cuy', 'Chinchilla', 'Jerbo', 'Rata doméstica', 'Ratón doméstico', 'Conejo', 'Roedor no identificado', 'Otra especie de roedor']
  };
  const TIME_SLOTS = [
    ['08:00', '8:00 a. m.'], ['09:00', '9:00 a. m.'], ['10:00', '10:00 a. m.'],
    ['11:00', '11:00 a. m.'], ['12:00', '12:00 p. m.'], ['13:00', '1:00 p. m.'],
    ['14:00', '2:00 p. m.'], ['15:00', '3:00 p. m.'], ['16:00', '4:00 p. m.'],
    ['17:00', '5:00 p. m.'], ['18:00', '6:00 p. m.'], ['19:00', '7:00 p. m.']
  ];
  const byId = id => document.getElementById(id);
  const form = byId('bookingForm');
  let selectedDate = '';
  let selectedTime = '';

  let reservedSlots = {};
  async function fetchAvailability(specialty, start, end) {
    const { data, error } = await window.andaraSupabase.rpc('disponibilidad_publica', { p_specialty: specialty, p_start: start, p_end: end });
    if (error) throw error;
    return data || {};
  }
  const localDateKey = date => `${date.getFullYear()}-${String(date.getMonth() + 1).padStart(2, '0')}-${String(date.getDate()).padStart(2, '0')}`;
  const displayDate = key => new Date(`${key}T12:00:00`).toLocaleDateString('es-PE', { weekday: 'long', year: 'numeric', month: 'long', day: 'numeric' });
  const selectedValue = name => form.elements[name].value;
  const message = (id, text) => { byId(id).textContent = text; };

  function populateBreeds(species) {
    const breedInput = byId('breed');
    const list = byId('breedSuggestions');
    breedInput.value = '';
    breedInput.disabled = !species;
    breedInput.placeholder = species ? 'Escribe o elige una sugerencia' : 'Primero elige la especie';
    list.replaceChildren(...(BREEDS[species] || []).map(label => {
      const option = document.createElement('option');
      option.value = label;
      return option;
    }));
  }

  function slotTaken(specialty, date, time) {
    return (reservedSlots[date] || []).includes(time);
  }

  async function renderDates() {
    const specialty = selectedValue('specialty');
    const wrap = byId('dateOptions');
    wrap.replaceChildren();
    selectedDate = '';
    selectedTime = '';
    byId('timeSection').classList.add('hidden');
    if (!specialty) {
      byId('dateHelp').textContent = 'Primero selecciona una especialidad para ver sus días de atención.';
      return;
    }
    const eligibleDays = OPEN_DAYS[specialty] || [];
    byId('dateHelp').textContent = `Atención habitual: ${eligibleDays.map(day => DAY_NAMES[day]).join(', ')}. El personal debe verificar la disponibilidad real.`;
    const today = new Date();
    today.setHours(0, 0, 0, 0);
    const start = new Date(today); start.setDate(start.getDate() + 1);
    const end = new Date(today); end.setDate(end.getDate() + 90);
    try {
      reservedSlots = await fetchAvailability(specialty, localDateKey(start), localDateKey(end));
    } catch (error) {
      byId('dateHelp').textContent = 'No se pudo consultar la disponibilidad. Revisa tu conexión e inténtalo de nuevo.';
      message('formError', error.message || 'Error al consultar los horarios.');
      return;
    }
    let count = 0;
    for (let offset = 1; offset <= 90; offset += 1) {
      const date = new Date(today);
      date.setDate(today.getDate() + offset);
      if (!eligibleDays.includes(date.getDay())) continue;
      const key = localDateKey(date);
      const available = TIME_SLOTS.some(([time]) => !slotTaken(specialty, key, time));
      const button = document.createElement('button');
      button.type = 'button';
      button.className = 'date-btn';
      button.disabled = !available;
      button.innerHTML = `<span>${DAY_SHORT[date.getDay()]} ${date.getDate()}</span><small>${date.toLocaleDateString('es-PE', { month: 'short' })}</small>`;
      button.setAttribute('aria-label', displayDate(key) + (available ? '' : ', sin horarios en las solicitudes registradas'));
      button.addEventListener('click', () => {
        wrap.querySelectorAll('.date-btn').forEach(item => item.classList.remove('selected'));
        button.classList.add('selected');
        selectedDate = key;
        selectedTime = '';
        renderTimes();
      });
      wrap.append(button);
      count += 1;
    }
    if (!count) byId('dateHelp').textContent = 'No se encontraron días de atención en los próximos 90 días.';
  }

  function renderTimes() {
    const wrap = byId('timeOptions');
    const specialty = selectedValue('specialty');
    wrap.replaceChildren();
    for (const [time, label] of TIME_SLOTS) {
      const taken = slotTaken(specialty, selectedDate, time);
      const button = document.createElement('button');
      button.type = 'button';
      button.className = 'time-btn';
      button.textContent = taken ? `${label} · ocupado` : label;
      button.disabled = taken;
      button.addEventListener('click', () => {
        wrap.querySelectorAll('.time-btn').forEach(item => item.classList.remove('selected'));
        button.classList.add('selected');
        selectedTime = time;
      });
      wrap.append(button);
    }
    byId('timeSection').classList.remove('hidden');
  }

  function validate() {
    message('formError', '');
    const data = new FormData(form);
    const name = String(data.get('ownerName') || '').trim();
    const type = String(data.get('documentType') || 'DNI');
    const documentNumber = String(data.get('documentNumber') || '').trim().toUpperCase();
    const phone = String(data.get('phone') || '').replace(/[\s()-]/g, '');
    if (!name || !documentNumber || !phone || !data.get('petName') || !data.get('species') || !data.get('breed') || !data.get('sex') || !data.get('reason') || !data.get('specialty') || !selectedDate || !selectedTime) {
      message('formError', 'Completa todos los campos y selecciona especialidad, fecha y hora.');
      return false;
    }
    if (type === 'DNI' && !/^\d{8}$/.test(documentNumber)) {
      message('formError', 'El DNI peruano debe tener exactamente 8 dígitos.');
      byId('documentNumber').focus();
      return false;
    }
    if (type === 'Pasaporte' && !/^[A-Z0-9][A-Z0-9-]{4,14}$/.test(documentNumber)) {
      message('formError', 'Escribe un número de pasaporte válido (5 a 15 caracteres alfanuméricos).');
      byId('documentNumber').focus();
      return false;
    }
    if (!/^(?:\+?51)?9\d{8}$/.test(phone)) {
      message('formError', 'Escribe un celular peruano válido de 9 dígitos, opcionalmente con +51.');
      byId('phone').focus();
      return false;
    }
    const date = new Date(`${selectedDate}T00:00:00`);
    const today = new Date(); today.setHours(0, 0, 0, 0);
    if (date <= today || !(OPEN_DAYS[selectedValue('specialty')] || []).includes(date.getDay())) {
      message('formError', 'La fecha ya no está disponible para esta especialidad. Selecciona otra.');
      renderDates();
      return false;
    }
    if (slotTaken(selectedValue('specialty'), selectedDate, selectedTime)) {
      message('formError', 'Ese horario acaba de ocuparse en las solicitudes guardadas. Elige otro horario.');
      renderTimes();
      return false;
    }
    return true;
  }

  function summaryMarkup() {
    const data = new FormData(form);
    const pairs = [
      ['Propietario', String(data.get('ownerName')).trim()],
      ['Documento', `${data.get('documentType')} · ${String(data.get('documentNumber')).trim().toUpperCase()}`],
      ['Teléfono', String(data.get('phone')).trim()], ['Mascota', String(data.get('petName')).trim()],
      ['Especie', data.get('species')], ['Raza', String(data.get('breed')).trim()], ['Sexo', data.get('sex')],
      ['Motivo', String(data.get('reason')).trim()], ['Especialidad', data.get('specialty')],
      ['Fecha', displayDate(selectedDate)], ['Hora', TIME_SLOTS.find(([time]) => time === selectedTime)?.[1] || selectedTime]
    ];
    return pairs.map(([label, value]) => `<div class="summary-item"><small>${label}</small><b>${String(value).replace(/[&<>"']/g, c => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]))}</b></div>`).join('');
  }

  async function submitBooking() {
    message('reviewError', '');
    if (!validate()) {
      byId('reviewCard').classList.add('hidden');
      byId('bookingCard').classList.remove('hidden');
      return;
    }
    const data = new FormData(form);
    const ownerName = String(data.get('ownerName')).trim();
    const docType = String(data.get('documentType'));
    const docNumber = String(data.get('documentNumber')).trim().toUpperCase();
    const phone = String(data.get('phone')).trim();
    const submitButton = byId('submitBooking');
    submitButton.disabled = true;
    submitButton.textContent = 'Enviando…';
    let code;
    try {
      const { data: bookingCode, error } = await window.andaraSupabase.rpc('crear_cita_publica', { p_request: {
        owner_name: ownerName, document_type: docType, document_number: docNumber, phone,
        pet_name: String(data.get('petName')).trim(), species: data.get('species'), breed: String(data.get('breed')).trim(), sex: data.get('sex'),
        reason: String(data.get('reason')).trim(), specialty: String(data.get('specialty')), date: selectedDate, time: selectedTime
      }});
      if (error) throw error;
      code = bookingCode;
    } catch (error) {
      message('reviewError', error.message?.includes('ocup') ? error.message : `No se pudo enviar la solicitud: ${error.message || 'revisa tu conexión e inténtalo de nuevo.'}`);
      await renderDates();
      submitButton.disabled = false;
      submitButton.textContent = 'Confirmar solicitud';
      return;
    }
    submitButton.disabled = false;
    submitButton.textContent = 'Confirmar solicitud';
    byId('bookingCard').classList.add('hidden');
    byId('reviewCard').classList.add('hidden');
    byId('confirmationCard').classList.remove('hidden');
    byId('confirmedSummary').innerHTML = summaryMarkup();
    byId('requestCode').textContent = code;
    confetti();
    window.scrollTo({ top: 0, behavior: 'smooth' });
  }

  function confetti() {
    const colors = ['#e7a8ba', '#9fc4a9', '#f1cf88', '#d7bddf', '#b8dce5'];
    for (let i = 0; i < 42; i += 1) {
      const piece = document.createElement('i');
      piece.className = 'confetti';
      piece.style.left = `${Math.random() * 100}vw`;
      piece.style.background = colors[i % colors.length];
      piece.style.animationDelay = `${Math.random() * .9}s`;
      piece.style.transform = `rotate(${Math.random() * 180}deg)`;
      document.body.append(piece);
      setTimeout(() => piece.remove(), 5200);
    }
  }

  byId('documentType').addEventListener('change', event => {
    const dni = event.target.value === 'DNI';
    byId('documentHint').textContent = dni ? 'DNI peruano: 8 dígitos.' : 'Pasaporte: 5 a 15 caracteres alfanuméricos.';
    byId('documentNumber').inputMode = dni ? 'numeric' : 'text';
    byId('documentNumber').maxLength = dni ? 8 : 15;
  });
  form.querySelectorAll('input[name="species"]').forEach(input => input.addEventListener('change', () => populateBreeds(input.value)));
  form.querySelectorAll('input[name="specialty"]').forEach(input => input.addEventListener('change', renderDates));
  byId('reviewBooking').addEventListener('click', () => {
    if (!validate()) return;
    byId('bookingSummary').innerHTML = summaryMarkup();
    byId('bookingCard').classList.add('hidden');
    byId('reviewCard').classList.remove('hidden');
    window.scrollTo({ top: 0, behavior: 'smooth' });
  });
  byId('editBooking').addEventListener('click', () => {
    byId('reviewCard').classList.add('hidden');
    byId('bookingCard').classList.remove('hidden');
    window.scrollTo({ top: 0, behavior: 'smooth' });
  });
  byId('submitBooking').addEventListener('click', submitBooking);
  document.querySelectorAll('a[href="web.html"],a[href^="web.html#"]').forEach(link => link.addEventListener('click', event => {
    if (window.parent !== window) {
      event.preventDefault();
      window.parent.postMessage({ type: 'andara-close-agenda' }, '*');
    }
  }));
})();
