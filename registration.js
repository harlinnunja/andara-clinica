(() => {
  const specialties = ['Cardiología veterinaria', 'Dermatología veterinaria', 'Oftalmología veterinaria', 'Traumatología veterinaria', 'Neurología veterinaria', 'Medicina interna'];
  const values = [
    'Calidad y profesionalismo médico.',
    'Amor y buen trato hacia las mascotas.',
    'Precios accesibles y transparentes.',
    'Rapidez y disponibilidad de atención.',
    'Variedad de servicios y especialidades.',
    'Seguimiento y atención personalizada.'
  ];  const breeds = {
    Perro: ['Mestizo / sin raza definida', 'Labrador retriever', 'Golden retriever', 'Pastor alemán', 'Bulldog francés', 'Bulldog inglés', 'Poodle', 'Shih tzu', 'Beagle', 'Yorkshire terrier', 'Schnauzer', 'Chihuahua', 'Cocker spaniel', 'Pomerania', 'Husky siberiano', 'Boxer', 'Dachshund', 'Rottweiler', 'Otra raza'],
    Gato: ['Doméstico de pelo corto', 'Doméstico de pelo largo', 'Sin raza definida', 'Persa', 'Siamés', 'Maine coon', 'Bengalí', 'Ragdoll', 'British shorthair', 'Angora', 'Esfinge', 'Otra raza o variedad'],
    Ave: ['Ninfa', 'Periquito', 'Canario', 'Agapornis', 'Loro', 'Cacatúa', 'Otra ave'],
    Roedor: ['Hámster', 'Cobaya', 'Chinchilla', 'Jerbo', 'Rata doméstica', 'Ratón doméstico', 'Otro roedor']
  };
  const $ = (selector, root = document) => root.querySelector(selector);
  const $$ = (selector, root = document) => [...root.querySelectorAll(selector)];
  const dialog = $('#registrationModal');
  const form = $('#registrationForm');
  const stepPanels = $$('[data-reg-step]');
  const progress = $$('[data-progress]');
  const toast = $('#toast');
  let currentStep = 0;
  let petSequence = 0;
  let importanceRating = 0;
  const continueButton = $('[data-reg-next]');

  function escapeHTML(value) {
    return String(value ?? '').replace(/[&<>"']/g, char => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[char]));
  }
  function notify(message) {
    toast.textContent = message;
    toast.classList.add('show');
    setTimeout(() => toast.classList.remove('show'), 3200);
  }
  function setStep(index) {
    currentStep = index;
    stepPanels.forEach((panel, i) => panel.hidden = i !== index);
    progress.forEach((button, i) => {
      button.classList.toggle('active', i === index);
      button.classList.toggle('done', i < index);
      button.setAttribute('aria-current', i === index ? 'step' : 'false');
    });
    $('[data-reg-prev]').hidden = index === 0;
    $('[data-reg-next]').hidden = index === 3;
    $('#createAccount').hidden = index !== 3;
    $('.reg-content').scrollTop = 0;
    if (index === 2) updatePreferenceState();
    if (index === 3) renderSummary();
  }
  function renderPreferenceOptions() {
    const host = $('#valueChoices');
    host.innerHTML = values.map((value, index) =>
      `<label class="choice"><input type="checkbox" name="topValues" value="${escapeHTML(value)}"><span>${escapeHTML(value)}</span></label>`
    ).join('');
    updatePreferenceState();
    updateRatingState();
  }
  function updatePreferenceState() {
    const boxes = $$('input[name="topValues"]');
    const checkedCount = boxes.filter(box => box.checked).length;
    boxes.forEach(box => {
      box.disabled = checkedCount >= 3 && !box.checked;
      box.closest('.choice').classList.toggle('disabled', box.disabled);
    });
    $('#valueCounter').textContent = `Has seleccionado ${checkedCount} de 3`;
    $('#valueHint').classList.toggle('is-complete', checkedCount === 3);
    continueButton.disabled = checkedCount !== 3;
    if (checkedCount === 3) $('#regError2').textContent = '';
  }
  function updateRatingState() {
    $$('.rating-option').forEach(button => {
      const selected = Number(button.dataset.rating) === importanceRating;
      button.classList.toggle('is-selected', selected);
      button.setAttribute('aria-pressed', String(selected));
    });
    $('#ratingCaption').textContent = `${importanceRating} de 3 ${importanceRating === 1 ? 'estrella' : 'estrellas'}`;
  }

  function freshForm() {
    form.reset();
    $('#petCards').replaceChildren();
    petSequence = 0;
    importanceRating = 0;
    renderPreferenceOptions();
    $$('input[name="communication"]').forEach(input => {
      input.disabled = false;
      input.closest('.choice').classList.remove('disabled');
    });
    addPet();
    setStep(0);
  }
  $('#openRegistration').addEventListener('click', () => {
    if (!dialog.open) dialog.showModal();
    freshForm();
    $('#ownerNames').focus();
  });
  $('#closeRegistration').addEventListener('click', () => dialog.close());
  dialog.addEventListener('click', event => { if (event.target === dialog) dialog.close(); });
  dialog.addEventListener('close', freshForm);
  progress.forEach(button => button.addEventListener('click', () => {
    const target = Number(button.dataset.progress);
    if (target < currentStep) setStep(target);
  }));
  $('[data-reg-prev]').addEventListener('click', () => setStep(Math.max(0, currentStep - 1)));
  $('[data-reg-next]').addEventListener('click', () => {
    if (!validateStep(currentStep)) return;
    if (currentStep === 2 && $$('input[name="topValues"]:checked').length !== 3) {
      $('#regError2').textContent = 'Selecciona exactamente 3 aspectos para continuar';
      return;
    }
    setStep(currentStep + 1);
  });

  $('#documentType').addEventListener('change', event => {
    const isDni = event.target.value === 'DNI';
    const input = $('#documentNumber');
    input.maxLength = isDni ? 8 : 12;
    input.inputMode = isDni ? 'numeric' : 'text';
    $('#documentHelp').textContent = isDni ? 'DNI peruano: 8 dígitos.' : 'Pasaporte: entre 6 y 12 letras o números.';
    input.value = '';
    input.setCustomValidity('');
  });
  $$('[data-toggle-password]').forEach(button => button.addEventListener('click', () => {
    const input = document.getElementById(button.dataset.togglePassword);
    const show = input.type === 'password';
    input.type = show ? 'text' : 'password';
    button.textContent = show ? 'Ocultar' : 'Mostrar';
  }));

  function validateStep(index) {
    const section = stepPanels[index];
    const error = $(`#regError${index}`);
    error.textContent = '';
    if (index === 0) {
      const type = $('#documentType').value;
      const doc = $('#documentNumber');
      const phone = $('#ownerPhone');
      const password = $('#ownerPassword');
      const confirm = $('#ownerPasswordConfirm');
      doc.setCustomValidity(type === 'DNI' && !/^\d{8}$/.test(doc.value.trim())
        ? 'El DNI debe tener 8 dígitos.'
        : type === 'Pasaporte' && !/^[A-Za-z0-9-]{6,12}$/.test(doc.value.trim()) ? 'Ingresa un pasaporte válido.' : '');
      phone.setCustomValidity(/^(?:51)?9\d{8}$/.test(phone.value.replace(/\D/g, '')) ? '' : 'Ingresa un celular peruano válido de 9 dígitos.');
      password.setCustomValidity(/^(?=.*[a-z])(?=.*[A-Z])(?=.*\d)(?=.*[^A-Za-z\d]).{10,}$/.test(password.value)
        ? '' : 'Usa al menos 10 caracteres con mayúscula, minúscula, número y símbolo.');
      confirm.setCustomValidity(confirm.value === password.value ? '' : 'Las contraseñas no coinciden.');
    }
    if (index === 1) {
      for (const birth of $$('[name="petBirth"]')) {
        birth.setCustomValidity(!birth.value || birth.value <= new Date().toISOString().slice(0, 10) ? '' : 'La fecha no puede ser futura.');
      }
    }
    const invalid = $$('input:required,select:required,textarea:required', section).find(field => !field.checkValidity());
    if (invalid) {
      error.textContent = invalid.validationMessage || 'Completa los campos obligatorios.';
      invalid.focus();
      return false;
    }
    return true;
  }
  function normalizePhone(phone) { return String(phone).replace(/\D/g, '').replace(/^51(?=9\d{8}$)/, ''); }

  function addPet() {
    const host = $('#petCards');
    const card = document.createElement('article');
    const index = petSequence++;
    card.className = 'pet-entry';
    card.dataset.petIndex = index;
    card.innerHTML = `<div class="pet-entry-head"><b>Mascota ${host.children.length + 1}</b>${host.children.length ? '<button class="text-btn" type="button" data-remove-pet>Quitar</button>' : ''}</div>
      <div class="reg-grid">
       <div class="reg-field"><label>Nombre de la mascota *</label><input name="petName" maxlength="80" required></div>
       <div class="reg-field"><label>Especie *</label><select name="petSpecies" required><option value="">Selecciona</option><option>Perro</option><option>Gato</option><option>Ave</option><option>Roedor</option></select></div>
       <div class="reg-field"><label>Raza o especie específica *</label><select name="petBreed" required disabled><option value="">Primero selecciona una especie</option></select></div>
       <div class="reg-field"><label>Sexo *</label><select name="petSex" required><option value="">Selecciona</option><option>Macho</option><option>Hembra</option></select></div>
       <div class="reg-field"><label>Fecha de nacimiento *</label><input type="date" name="petBirth" max="${new Date().toISOString().slice(0, 10)}" required></div>
       <div class="reg-field"><label>¿Está esterilizada? *</label><select name="sterilized" required><option value="">Selecciona</option><option>Sí</option><option>No</option><option>No lo sé</option></select></div>
       <div class="reg-field full"><label>Fotografía de la mascota</label><div style="display:flex;align-items:center;gap:12px;flex-wrap:wrap"><input type="file" name="petPhoto" accept="image/*"><img class="pet-photo-preview" alt="Vista previa de la mascota"></div><small>La foto quedará en la ficha de la mascota visible desde el CRM.</small></div>
       <div class="reg-field full"><label>Alergias</label><textarea name="petAllergies" placeholder="Escribe las alergias conocidas"></textarea></div>
       <div class="reg-field full"><label>Enfermedades o condiciones médicas</label><textarea name="petConditions" placeholder="Escribe enfermedades o condiciones médicas conocidas"></textarea></div>
       <div class="reg-field full"><label>Tratamientos actuales</label><textarea name="petTreatments" placeholder="Escribe los tratamientos actuales"></textarea></div>
      </div>`;
    host.appendChild(card);
    const species = $('[name="petSpecies"]', card);
    const breed = $('[name="petBreed"]', card);
    species.addEventListener('change', () => {
      breed.innerHTML = '<option value="">Selecciona raza o variedad</option>' + (breeds[species.value] || []).map(item => `<option>${escapeHTML(item)}</option>`).join('');
      breed.disabled = !species.value;
    });
    $('[name="petPhoto"]', card).addEventListener('change', event => {
      const file = event.target.files[0];
      const preview = $('.pet-photo-preview', card);
      if (!file) { preview.removeAttribute('src'); preview.style.display = 'none'; return; }
      if (!file.type.startsWith('image/')) { event.target.value = ''; return; }
      preview.src = URL.createObjectURL(file);
      preview.style.display = 'block';
    });
    $('[data-remove-pet]', card)?.addEventListener('click', () => {
      card.remove();
      [...host.children].forEach((pet, i) => $('.pet-entry-head b', pet).textContent = `Mascota ${i + 1}`);
      if (!host.children.length) addPet();
    });
  }
  $('#addPet').addEventListener('click', addPet);

  $('#valueChoices').addEventListener('change', event => {
    if (event.target.name === 'topValues') updatePreferenceState();
  });
  $('#importanceRating').addEventListener('click', event => {
    const button = event.target.closest('[data-rating]');
    if (!button) return;
    importanceRating = Number(button.dataset.rating);
    updateRatingState();
  });
  renderPreferenceOptions();

  $('#communicationChoices').addEventListener('change', () => {
    const boxes = $$('input[name="communication"]');
    const checked = boxes.filter(box => box.checked);
    boxes.forEach(box => {
      box.disabled = checked.length >= 2 && !box.checked;
      box.closest('.choice').classList.toggle('disabled', box.disabled);
    });
  });
  function chosen(name) { return $$(`input[name="${name}"]:checked`).map(input => input.value); }
  function petValues() {
    return $$('.pet-entry').map(card => ({
      card, name: $('[name="petName"]', card).value.trim(), species: $('[name="petSpecies"]', card).value,
      breed: $('[name="petBreed"]', card).value, sex: $('[name="petSex"]', card).value,
      birth: $('[name="petBirth"]', card).value, sterilized: $('[name="sterilized"]', card).value,
      photoFile: $('[name="petPhoto"]', card).files[0], allergies: $('[name="petAllergies"]', card).value.trim(),
      conditions: $('[name="petConditions"]', card).value.trim(), treatments: $('[name="petTreatments"]', card).value.trim()
    }));
  }
  function renderSummary() {
    const ownerName = `${$('#ownerNames').value.trim()} ${$('#ownerSurnames').value.trim()}`;
    const consents = [['Recordatorios', $('[name="consentReminders"]').checked], ['Promociones', $('[name="consentPromos"]').checked], ['Novedades', $('[name="consentNews"]').checked]];
    const box = (title, content, step) => `<article class="summary-box"><h4>${title}<button class="summary-edit" type="button" data-edit-step="${step}">Editar</button></h4>${content}</article>`;
    const petsHTML = petValues().map(p => `<p><b>${escapeHTML(p.name)}</b> · ${escapeHTML(p.species)} · ${escapeHTML(p.breed)} · ${escapeHTML(p.sex)} · ${escapeHTML(p.birth)}${p.photoFile ? ' · foto adjunta' : ''}</p>`).join('');
    $('#registrationSummary').innerHTML =
      box('Propietario', `<p><b>${escapeHTML(ownerName)}</b></p><p>${escapeHTML($('#documentType').value)} · ${escapeHTML($('#documentNumber').value)}</p><p>${escapeHTML($('#ownerPhone').value)} · ${escapeHTML($('#ownerEmail').value)}</p><p>Distrito: ${escapeHTML($('#ownerDistrict').value)}</p>`, 0) +
      box('Mascotas', petsHTML, 1) +
      box('Medios de pago', `<p>${chosen('paymentMethods').map(escapeHTML).join(' · ') || 'Sin preferencias indicadas'}</p>`, 2) +
      box('Comunicación', `<p>${chosen('communication').map(escapeHTML).join(' · ') || 'Sin preferencias indicadas'}</p>`, 2) +
      box('Autorizaciones', `<p>${consents.filter(consent => consent[1]).map(consent => escapeHTML(consent[0])).join(' · ') || 'No otorgadas'}</p>`, 2) +
      box('Tres aspectos más valorados', chosen('topValues').map(escapeHTML).join('<br>'), 2) +
      box('Importancia para ANDARA', `<p>${importanceRating} de 3 ${importanceRating === 1 ? 'estrella' : 'estrellas'}</p>`, 2);
    $$('[data-edit-step]').forEach(button => button.addEventListener('click', () => setStep(Number(button.dataset.editStep))));
  }
  async function compressImage(file) {
    return new Promise((resolve, reject) => {
      const reader = new FileReader();
      reader.onload = () => {
        const image = new Image();
        image.onload = () => {
          const canvas = document.createElement('canvas');
          const scale = Math.min(1, 1000 / Math.max(image.width, image.height));
          canvas.width = Math.round(image.width * scale);
          canvas.height = Math.round(image.height * scale);
          canvas.getContext('2d').drawImage(image, 0, 0, canvas.width, canvas.height);
          resolve(canvas.toDataURL('image/jpeg', .78));
        };
        image.onerror = reject;
        image.src = reader.result;
      };
      reader.onerror = reject;
      reader.readAsDataURL(file);
    });
  }
  function petAge(birth) {
    const born = new Date(`${birth}T12:00:00`);
    const months = Math.max(0, (new Date().getFullYear() - born.getFullYear()) * 12 + new Date().getMonth() - born.getMonth());
    return months < 12 ? `${months} meses` : `${Math.floor(months / 12)} años`;
  }
  function celebratoryConfetti() {
    const layer = $('#celebration');
    const colors = ['#efadc0', '#d8e8d4', '#f3d99a', '#d9d2f0', '#f5c6a5', '#c8e6ed'];
    $$('.confetti', layer).forEach(piece => piece.remove());
    for (let i = 0; i < 90; i++) {
      const piece = document.createElement('i');
      piece.className = `confetti${i % 7 === 0 ? ' ribbon' : ''}`;
      piece.style.left = `${Math.random() * 100}%`;
      piece.style.background = colors[i % colors.length];
      piece.style.setProperty('--duration', `${3.8 + Math.random() * 1.4}s`);
      piece.style.setProperty('--delay', `${Math.random() * .8}s`);
      piece.style.setProperty('--drift', `${Math.random() * 180 - 90}px`);
      layer.appendChild(piece);
    }
    layer.classList.add('show');
    setTimeout(() => layer.classList.remove('show'), 4800);
  }

  form.addEventListener('submit', async event => {
    event.preventDefault();
    const error = $('#regError3');
    error.textContent = '';
    if (!$('#privacyAccepted').checked) { error.textContent = 'Debes aceptar la política de privacidad para continuar.'; return; }
    const button = $('#createAccount');
    button.disabled = true;
    button.textContent = 'GUARDANDO…';
    try {
      const names = $('#ownerNames').value.trim();
      const surnames = $('#ownerSurnames').value.trim();
      const fullPhone = normalizePhone($('#ownerPhone').value);
      const ownerEmail = $('#ownerEmail').value.trim().toLowerCase();
      const pets = [];
      for (const pet of petValues()) {
        const photo = pet.photoFile ? await compressImage(pet.photoFile) : '';
        const history = [pet.conditions && `Enfermedades o condiciones: ${pet.conditions}`, pet.allergies && `Alergias: ${pet.allergies}`, pet.treatments && `Tratamientos actuales: ${pet.treatments}`].filter(Boolean).join('\n');
        pets.push({
          nombre: pet.name, especie: pet.species, raza: pet.breed, sexo: pet.sex,
          fecha_nacimiento: pet.birth, peso_kg: '', antecedentes: history, foto_data: photo,
          alergias: pet.allergies, tratamientos: pet.treatments,
          observaciones: `Esterilizada: ${pet.sterilized}`, esterilizada: pet.sterilized,
          calificacion: 0, servicios: []
        });
      }
      const consentPurposes = [
        $('[name="consentReminders"]').checked && 'Recordatorios',
        $('[name="consentPromos"]').checked && 'Promociones y descuentos',
        $('[name="consentNews"]').checked && 'Novedades y campañas'
      ].filter(Boolean);
      const ownerName = `${names} ${surnames}`;
      const commercialConsent = $('[name="consentPromos"]').checked || $('[name="consentNews"]').checked;
      const owner = {
        nombre: ownerName, celular: fullPhone, correo: ownerEmail,
        documento_tipo: $('#documentType').value,
        documento_numero: $('#documentNumber').value.trim().toUpperCase(),
        notas: $('#ownerDistrict').value,
        preferencias: {
          paymentMethods: chosen('paymentMethods'),
          communication: chosen('communication'),
          values: chosen('topValues'),
          importanceRating
        },
        consentimiento_comercial: commercialConsent,
        consentimiento_fecha: commercialConsent ? new Date().toISOString() : '',
        consentimiento_canal: chosen('communication').join(', '),
        consentimiento_finalidad: consentPurposes.join(', ')
      };continueButton.disabled = currentStep === 2 && checkedCount !== 3;
      const { error: signupError } = await window.andaraSupabase.auth.signUp({
        email: ownerEmail,
        password: $('#ownerPassword').value,
        options: { data: { tipo: 'cliente', nombre: ownerName } }
      });
      if (signupError) throw signupError;
      const { error: saveError } = await window.andaraSupabase.rpc('registrar_familia_publica', { p_owner: owner, p_pets: pets });
      if (saveError) throw saveError;
      dialog.close();
      celebratoryConfetti();
      notify('Registro enviado a ANDARA. Ya está disponible para el equipo.');
    } catch (saveError) {
      error.textContent = saveError?.message?.includes('already registered')
        ? 'Este correo ya tiene una cuenta. Comunícate por WhatsApp para recibir ayuda.'
        : `No se pudo guardar tu registro: ${saveError?.message || 'revisa tu conexión e inténtalo de nuevo.'}`;
    } finally {
      button.disabled = false;
      button.textContent = 'CREAR MI CUENTA';
    }
  });
})();
