(() => {
  'use strict';
  const $ = (s, r = document) => r.querySelector(s);
  const store = window.andaraSupabase;
  const PRODUCTS = {
    cuerda: ['Set de juguetes de cuerda para perros', 26.9, 'tienda-set-juguetes-cuerda.jpg'],
    disco: ['Disco interactivo para perros', 21.9, 'tienda-disco-interactivo.jpg'],
    lickmat: ['Lick Mat – Plato interactivo', 27, 'tienda-lick-mat.jpg'],
    collar: ['Collar para gato – Talla XS', 11.9, 'tienda-collar-gato-xs.jpg'],
    bandana: ['Bandana ANDARA para perros', 16.9, 'tienda-bandana-andara.jpg'],
    arnes: ['Arnés acolchado ANDARA', 51.9, 'tienda-arnes-acolchado.jpg']
  };
  const money = n => 'S/ ' + Number(n || 0).toFixed(2);
  const esc = v => String(v ?? '').replace(/[&<>"']/g, c => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
  const btnCopy = async text => { try { await navigator.clipboard.writeText(text); alert('Copiado.'); } catch { alert('No se pudo copiar. Selecciona el número y cópialo.'); } };
  const confetti = () => {
    const box = document.createElement('div'); box.className = 'petshop-confetti';
    const colors = ['#CBB79A','#0D1B2A','#6B9B85','#D69C58'];
    for (let i = 0; i < 90; i++) { const p = document.createElement('i'); p.style.left = Math.random()*100+'%'; p.style.background = colors[i%colors.length]; p.style.animationDelay = Math.random()*.55+'s'; p.style.transform = `rotate(${Math.random()*180}deg)`; box.append(p); }
    document.body.append(box); setTimeout(() => box.remove(), 3000);
  };
  function start() {
    if (!$('#cartPanel') || !$('#cartItems')) return;
    const dialog = document.createElement('dialog'); dialog.className='petshop-checkout'; dialog.id='petshopCheckout'; document.body.append(dialog);
    const cartPanel = $('#cartPanel');
    const drawButton = () => {
      const summary = cartPanel.querySelector('.cart-summary'); if (!summary || $('#continuePetshop')) return;
      summary.insertAdjacentHTML('beforeend','<button type="button" class="petshop-submit" id="continuePetshop">Continuar al pago</button>');
      $('#continuePetshop').addEventListener('click', openCheckout);
    };
  const cart = () => typeof petShopCart !== 'undefined' ? petShopCart : (window.petShopCart || {});
    const cartTotal = () => Object.entries(cart()).reduce((s,[sku,q])=>s+(PRODUCTS[sku]?.[1]||0)*Number(q||0),0);
    function renderCatalog(rows) {
      const petshopGrid=$('#petshopGrid'), pharmacyGrid=$('#pharmacyGrid');
      const available=(rows||[]).filter(row=>row.activo!==false);
      Object.keys(PRODUCTS).forEach(key=>delete PRODUCTS[key]);
      const publicProducts=window.petShopProducts||{};
      Object.keys(publicProducts).forEach(key=>delete publicProducts[key]);
      const groups={petshop:[],farmacia:[]};
      if(!available.length){if(petshopGrid)petshopGrid.innerHTML='<p class="pharmacy-loading">No hay productos activos en la tienda.</p>';if(pharmacyGrid)pharmacyGrid.innerHTML='<p class="pharmacy-loading">Pronto agregaremos productos de farmacia veterinaria.</p>';renderPetShopCart();return;}
      available.forEach(row=>{
        const sku=String(row.sku||''); if(!sku)return;
        const price=Math.round(Number(row.precio||0)*100), demo=Boolean(row.es_demo);
        const item={sku,name:String(row.nombre||'Producto'),price,image:String(row.imagen||'farmacia-producto-demo.svg'),description:String(row.descripcion||''),category:String(row.categoria||''),demo};
        const type=row.tipo_producto==='farmacia'?'farmacia':'petshop'; groups[type].push(item);
        if(!demo&&price>0){PRODUCTS[sku]=[item.name,price,item.image];publicProducts[sku]={name:esc(item.name),price,demo:false};}
      });
      const card=item=>`<article class="product-card"><div class="product-photo"><img src="${esc(item.image)}" alt="${esc(item.name)}" loading="lazy"><span class="product-demo-badge" ${item.demo?'':'hidden'}>DEMO</span></div><div class="product-info"><p class="eyebrow">${esc(item.category||'Cuidado veterinario')}</p><h3>${esc(item.name)}</h3><p>${esc(item.description)}</p><p class="product-price">${item.demo?'Precio por definir':money(item.price/100)}</p>${item.demo?'<button class="add-cart" type="button" disabled>Ejemplo · no disponible</button>':`<button class="add-cart" type="button" data-add-to-cart="${esc(item.sku)}">Agregar al carrito</button>`}</div></article>`;
      if(petshopGrid)petshopGrid.innerHTML=groups.petshop.length?groups.petshop.map(card).join(''):'<p class="pharmacy-loading">No hay productos activos en la tienda.</p>';
      if(pharmacyGrid)pharmacyGrid.innerHTML=groups.farmacia.length?groups.farmacia.map(card).join(''):'<p class="pharmacy-loading">Pronto agregaremos productos de farmacia veterinaria.</p>';
      renderPetShopCart();
    }
    async function loadCatalog() {
      if(!store){const host=$('#pharmacyGrid');if(host)host.innerHTML='<p class="pharmacy-loading">El catálogo estará disponible cuando se configure la conexión.</p>';return;}
      const result=await store.from('petshop_catalog').select('sku,nombre,precio,imagen,activo,tipo_producto,categoria,descripcion,es_demo').eq('activo',true).order('tipo_producto').order('nombre');
      if(result.error){const host=$('#pharmacyGrid');if(host)host.innerHTML='<p class="pharmacy-loading">Actualiza el catálogo ejecutando la versión nueva de supabase-petshop.sql en Supabase.</p>';return;}
      if(Array.isArray(result.data))renderCatalog(result.data);
    }
    function openCheckout() {
      const items=Object.entries(cart()).filter(([sku,q])=>PRODUCTS[sku]&&Number(q)>0);
      if (!items.length) return alert('Agrega al menos un producto antes de continuar.');
      const orderItems=items.map(([sku,q])=>({sku,quantity:Number(q)}));
      const total=cartTotal(); const token=crypto.randomUUID();
      dialog.innerHTML=`<header class="petshop-checkout-head"><h2>Datos y pago de tu pedido</h2><button type="button" id="closePetshop" aria-label="Cerrar">×</button></header><div class="petshop-checkout-body"><form id="petshopForm"><div class="petshop-checkout-grid"><section class="petshop-checkout-card"><h3>Datos de envío</h3><div class="petshop-checkout-fields"><label>Nombres *<input name="firstName" autocomplete="given-name" required maxlength="80"></label><label>Apellidos *<input name="lastName" autocomplete="family-name" required maxlength="100"></label><label>DNI (8 dígitos) *<input name="dni" inputmode="numeric" pattern="[0-9]{8}" maxlength="8" required></label><label>Celular *<input name="phone" inputmode="numeric" pattern="9[0-9]{8}" maxlength="9" required></label><label>Correo *<input name="email" type="email" autocomplete="email" required></label><label>Departamento *<input name="department" required value="La Libertad"></label><label>Provincia *<input name="province" required value="Trujillo"></label><label>Distrito *<input name="district" required></label><label class="wide">Dirección completa *<input name="address" autocomplete="street-address" required></label><label class="wide">Referencia<input name="reference" maxlength="180"></label><label class="wide"><span><input type="checkbox" name="privacyAccepted" required style="width:auto"> Acepto la política de privacidad y el uso de mis datos para procesar esta compra.</span></label></div></section><section class="petshop-checkout-card"><h3>Pago y comprobante</h3><p class="petshop-checkout-note">El total exacto de tu compra es <b>${money(total)}</b>. Nuestro equipo verificará el ingreso antes de preparar el pedido.</p><div class="petshop-payment-options"><label class="petshop-payment-option"><input type="radio" name="paymentMethod" value="Yape" checked> Yape</label><label class="petshop-payment-option"><input type="radio" name="paymentMethod" value="Transferencia BCP"> Transferencia BCP</label></div><div id="petshopPaymentInfo"></div><label class="petshop-note">Comprobante JPG, PNG o PDF (máximo 5 MB) *<input id="petshopProof" type="file" accept="image/jpeg,image/png,application/pdf" required></label><div id="petshopProofPreview"></div><p class="petshop-checkout-error" id="petshopError" role="alert"></p><div class="petshop-checkout-total"><span>Total</span><span>${money(total)}</span></div><button class="petshop-submit" id="petshopSubmit" type="submit">ACEPTAR Y FINALIZAR COMPRA</button></section></div></form></div>`;
      $('#closePetshop').onclick=()=>dialog.close();
      const payment=()=>{const method=$('#petshopForm').elements.paymentMethod.value;$('#petshopPaymentInfo').innerHTML=method==='Yape'?`<p class="petshop-checkout-note">Escanea nuestro código QR desde tu aplicación Yape y realiza el pago correspondiente.</p><img class="petshop-yape-qr" id="yapeQR" src="andara-yape-qr.jpeg" alt="Código QR original de Yape para ANDARA, importe ${money(total)}">`:`<p class="petshop-checkout-note">Realiza la transferencia por el importe exacto de tu compra y adjunta tu comprobante de pago.</p><div class="petshop-bank-line"><span><b>BCP · Ahorros en soles</b><br>Número de cuenta: 57001725816002</span><button type="button" class="btn small" data-copy="57001725816002">Copiar cuenta</button></div><div class="petshop-bank-line"><span>CCI: 00257010172581600200</span><button type="button" class="btn small" data-copy="00257010172581600200">Copiar CCI</button></div>`;$('#petshopPaymentInfo').querySelectorAll('[data-copy]').forEach(b=>b.onclick=()=>btnCopy(b.dataset.copy));const qr=$('#yapeQR');if(qr)qr.onclick=()=>window.open(qr.src,'_blank','noopener');};
      $('#petshopForm').addEventListener('change',e=>{if(e.target.name==='paymentMethod')payment();}); payment();
      $('#petshopProof').addEventListener('change',e=>preview(e.target.files[0]));
      $('#petshopForm').addEventListener('submit',e=>submitOrder(e,orderItems,total,token));
      dialog.showModal();
    }
    function preview(file) {
      const host=$('#petshopProofPreview'); host.replaceChildren(); if(!file)return;
      if(file.size>5242880){$('#petshopError').textContent='El archivo supera 5 MB.';$('#petshopProof').value='';return;}
      if(file.type.startsWith('image/')) {const img=document.createElement('img');img.className='petshop-proof-preview';img.src=URL.createObjectURL(file);host.append(img);}
      else host.textContent='PDF listo: '+file.name;
    }
    async function submitOrder(event,items,total,token) {
      event.preventDefault(); const form=event.currentTarget, button=$('#petshopSubmit'), error=$('#petshopError'), proof=$('#petshopProof').files[0];
      error.textContent=''; if(!store){error.textContent='La conexión de la tienda no está lista. Actualiza la página e inténtalo otra vez.';return;}
      if(!proof){error.textContent='Adjunta el comprobante de pago para continuar.';return;}
      if(!['image/jpeg','image/png','application/pdf'].includes(proof.type)||proof.size>5242880){error.textContent='Usa un archivo JPG, PNG o PDF de hasta 5 MB.';return;}
      button.disabled=true;button.textContent='Registrando pedido…';
      try {
        const d=new FormData(form);
        const payload={firstName:d.get('firstName'),lastName:d.get('lastName'),dni:d.get('dni'),phone:d.get('phone'),email:d.get('email'),department:d.get('department'),province:d.get('province'),district:d.get('district'),address:d.get('address'),reference:d.get('reference'),privacyAccepted:d.has('privacyAccepted'),paymentMethod:d.get('paymentMethod')};
        const {data:created,error:createError}=await store.rpc('petshop_crear_pedido',{p_datos:payload,p_items:items,p_idempotencia:token});
        if(createError)throw createError; const order=Array.isArray(created)?created[0]:created; if(!order?.id)throw new Error('No se recibió el número del pedido.');
        const path=order.id+'/payment-proof';
        const {error:uploadError}=await store.storage.from('petshop-payment-proofs').upload(path,proof,{contentType:proof.type,upsert:false});
        if(uploadError && String(uploadError.statusCode||uploadError.status||'')!=='409')throw uploadError;
        const {data:finished,error:finishError}=await store.rpc('petshop_finalizar_pedido_publico',{p_pedido_id:order.id,p_nombre_archivo:proof.name,p_tipo_archivo:proof.type,p_tamano:proof.size});
        if(finishError)throw finishError;
        dialog.innerHTML=`<div class="petshop-thanks"><p class="eyebrow">Pedido recibido</p><h2>¡GRACIAS POR TU COMPRA!</h2><p>En ANDARA estamos felices de formar parte del bienestar de tu compañero de vida.</p><p>Hemos recibido tu pedido y la evidencia de pago. Nuestro equipo verificará la operación y se comunicará contigo para confirmar tu compra.</p><p>Código de pedido</p><div class="petshop-order-code">${esc(order.codigo)}</div><p>Total: <b>${money(order.total||total)}</b></p><p class="petshop-checkout-note">La confirmación por correo está pendiente de configurar en el sistema.</p><button type="button" class="petshop-submit" id="petshopBack">Volver a la tienda</button></div>`;
        $('#petshopBack').onclick=()=>dialog.close(); const activeCart=cart(); Object.keys(activeCart).forEach(k=>delete activeCart[k]); if(typeof renderPetShopCart==='function')renderPetShopCart();
        confetti();
      } catch(e) { error.textContent='No se pudo finalizar: '+(e.message||'revisa tu conexión e inténtalo otra vez.');button.disabled=false;button.textContent='ACEPTAR Y FINALIZAR COMPRA'; }
    }
    drawButton(); new MutationObserver(drawButton).observe(cartPanel,{childList:true,subtree:true});
    loadCatalog();
  }
  if(document.readyState==='loading')document.addEventListener('DOMContentLoaded',start,{once:true});else start();
})();
