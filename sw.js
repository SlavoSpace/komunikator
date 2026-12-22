/* zdzislaw.dysza.app — program powiadomień w tle (service worker). Wersja 2026-12-22 19:31 · 70b81cd. S40, 23.11.2026.
   Dostaje powiadomienie od usługi przeglądarki (treść przychodzi zaszyfrowana, przeglądarka ją odszyfrowuje), pokazuje je
   i dopiero po pokazaniu odsyła do bazy potwierdzenie: numer powiadomienia i jego losowy znak (bez sesji osoby).
   Stuknięcie w powiadomienie otwiera aplikację, a powiadomienie z rozmowy (wersja 0.8) — od razu tę rozmowę.
   Baza w odpowiedzi na potwierdzenie podaje liczbę nieprzeczytanych wiadomości osoby (wersja 0.9) — trafia ona na ikonę aplikacji.
   Powiadomienie o decyzji w sprawie wniosku o zmianę płatności (wersja 0.10) otwiera rozmowę ze ZDZISŁAWEM.
   Niczego nie przechowuje — strona zawsze idzie z sieci. */
var BAZA = 'https://srmiealxhcbjornmnboe.supabase.co';
var KLUCZ = 'sb_publishable_NkiS-_7GBmW5d3ufWjjFEg_CuCpaADz';
// obrazek i znaczek powiadomienia: adresy z wersją pliku wstawia zbuduj.py

self.addEventListener('install', function () { self.skipWaiting(); });
self.addEventListener('activate', function (e) { e.waitUntil(self.clients.claim()); });

// potwierdzenie do bazy; wynik: liczba nieprzeczytanych wiadomości osoby albo null, gdy baza jej nie podała
// (baza sprzed migracji 011 odpowiada bez treści; brak sieci — powiadomienie i tak pokazane)
function potwierdz(id, znak, co) {
  if (!id || !znak) return Promise.resolve(null);
  return fetch(BAZA + '/rest/v1/rpc/zdzislaw_doszlo', {
    method: 'POST', keepalive: true, cache: 'no-store',
    headers: { apikey: KLUCZ, Authorization: 'Bearer ' + KLUCZ, 'Content-Type': 'application/json' },
    body: JSON.stringify({ p_id: id, p_znak: znak, p_co: co })
  }).then(function (o) {
    if (!o || !o.ok || o.status === 204) return null;
    return o.json().then(function (n) { return typeof n === 'number' && isFinite(n) && n >= 0 ? Math.floor(n) : null; }, function () { return null; });
  }, function () { return null; });
}
// liczba nieprzeczytanych na ikonie aplikacji (iPhone i iPad: aplikacja z ekranu początkowego; komputer: aplikacja
// zainstalowana); null — baza nie podała liczby, ikona zostaje, jak była; 0 — liczba znika z ikony
function plakietka(n) {
  var nav = self.navigator;
  if (n === null || n === undefined || !nav || typeof nav.setAppBadge !== 'function') return Promise.resolve();
  try {
    var p = n > 0 ? nav.setAppBadge(n) : (typeof nav.clearAppBadge === 'function' ? nav.clearAppBadge() : nav.setAppBadge(0));
    return Promise.resolve(p).then(function () {}, function () { /* system nie pozwolił — powiadomienie i tak pokazane */ });
  } catch (x) { return Promise.resolve(); }
}
function okna() { return self.clients.matchAll({ type: 'window', includeUncontrolled: true }); }
function powiedzOknom(wiadomosc) {
  return okna().then(function (lista) { lista.forEach(function (o) { o.postMessage(wiadomosc); }); }, function () {});
}

// Własne dźwięki aplikacji (wersja 0.26): gdy aplikacja jest otwarta i widoczna, dźwięk nowej wiadomości gra ona sama —
// powiadomienie pokazane w tej samej chwili przychodzi wtedy po cichu (inaczej grałyby dwa dźwięki naraz). Pytam widoczne
// okna aplikacji i czekam na odpowiedź najwyżej ćwierć sekundy; strona sprzed 0.26, strona z wyłączonymi dźwiękami albo
// brak odpowiedzi — powiadomienie z dźwiękiem systemu, jak dotąd. Alarm zawsze przychodzi z dźwiękiem.
function oknoGra() {
  if (typeof MessageChannel !== 'function') return Promise.resolve(false);
  return okna().then(function (lista) {
    var widoczne = lista.filter(function (o) { return o.visibilityState === 'visible'; });
    if (!widoczne.length) return false;
    return new Promise(function (wynik) {
      var koniec = false, zamknij = function (w) { if (!koniec) { koniec = true; wynik(w); } };
      setTimeout(function () { zamknij(false); }, 250);
      widoczne.forEach(function (o) {
        try {
          var k = new MessageChannel();
          k.port1.onmessage = function (e) { if (e.data && e.data.gra === true) zamknij(true); };
          o.postMessage({ typ: 'dzwiek' }, [k.port2]);
        } catch (x) { /* to okno nie odpowie */ }
      });
    });
  }, function () { return false; });
}

// pole „r” przesyłki: rodzaj powiadomienia, a po dwukropku numer rozmowy („wiadomosc:12”, „wzmianka:12”, od 0.21 „gra:12” —
// ruch w Piątce); próbne: „proba”; decyzja o wniosku o zmianę płatności: „wniosek” (bez rozmowy — prowadzi do rozmowy ze ZDZISŁAWEM);
// od 0.24 alarm: „alarm:12” (padł w rozmowie, do której osoba należy) albo samo „alarm” (prowadzi do aplikacji — tam stoi ekran alarmu)
function zRozmowy(d) {
  var r = String((d && d.r) || ''), m = /^([a-z]+):([0-9]{1,15})$/.exec(r);
  return m ? { rodzaj: m[1], rozmowa: Number(m[2]) } : { rodzaj: r, rozmowa: 0 };
}
// powiadomienie przyszło: pokaż je, potem potwierdź w bazie, postaw liczbę na ikonie aplikacji i daj znać otwartej aplikacji
function naPush(e) {
  var d = {};
  try { d = e.data ? e.data.json() : {}; } catch (x) { d = { b: e.data ? e.data.text() : '' }; }
  var z = zRozmowy(d);
  var opcje = { body: d.b || '', icon: 'ikona-192.png?v=cf73da56', badge: 'znaczek-96.png?v=fde1703e', lang: 'pl', data: { id: d.id, z: d.z, u: d.u || './', r: z.rozmowa, k: z.rodzaj } };
  // z jednej rozmowy na ekranie zostaje jedno powiadomienie o wiadomościach i jedno o oznaczeniu: nowe zastępuje stare
  // i znów daje znać; pozostałe (próbne): ponowiona wysyłka zastępuje to samo powiadomienie
  if (z.rodzaj === 'alarm') { opcje.tag = 'zdz-alarm'; opcje.renotify = true; opcje.requireInteraction = true; }      // alarm: jedno powiadomienie, powtórka znów daje znać; zostaje na ekranie do stuknięcia (albo do „OK” w aplikacji)
  else if (z.rozmowa) { opcje.tag = (z.rodzaj === 'wzmianka' ? 'zdz-w' : 'zdz-r') + z.rozmowa; opcje.renotify = true; }
  else if (d.id) opcje.tag = 'zdz-' + d.id;
  e.waitUntil((z.rodzaj === 'alarm' ? Promise.resolve(false) : oknoGra())
    .then(function (gra) { if (gra) opcje.silent = true; return self.registration.showNotification(d.t || 'ZDZISŁAW', opcje); })
    .then(function () { return potwierdz(d.id, d.z, 'pokazano'); })
    .then(plakietka)
    .then(function () { return powiedzOknom({ typ: 'powiadomienie', id: d.id, rozmowa: z.rozmowa }); }));
}
// stuknięcie w powiadomienie: zapisz „otwarto” i pokaż aplikację (otwarte okno na wierzch albo nowe); powiadomienie
// z rozmowy prowadzi prosto do niej — otwarte okno dostaje jej numer, nowe otwiera się z adresem „?r=numer”; powiadomienie
// o decyzji w sprawie wniosku prowadzi do rozmowy ze ZDZISŁAWEM (otwarte okno dostaje wiadomość, nowe — adres „?z=1”);
// powiadomienie o ruchu w Piątce („gra”) otwiera rozmowę od razu na planszy (wiadomość z „gra”, adres z „&g=1”)
function naKlik(e) {
  var d = e.notification.data || {}, r = Number(d.r) || 0, zdz = !r && d.k === 'wniosek', gra = !!r && d.k === 'gra';
  e.notification.close();
  e.waitUntil(Promise.all([
    potwierdz(d.id, d.z, 'otwarto').then(function () { return powiedzOknom({ typ: 'otwarto', id: d.id }); }),
    okna().then(function (lista) {
      var okno = null;
      for (var i = 0; i < lista.length; i++) {
        if ('focus' in lista[i] && (!okno || (lista[i].visibilityState === 'visible' && okno.visibilityState !== 'visible'))) okno = lista[i];
      }
      if (!okno) return self.clients.openWindow(r ? './?r=' + r + (gra ? '&g=1' : '') : zdz ? './?z=1' : (d.u || './'));
      if (r) okno.postMessage(gra ? { typ: 'rozmowa', rozmowa: r, gra: true } : { typ: 'rozmowa', rozmowa: r });
      else if (zdz) okno.postMessage({ typ: 'zdzislaw' });
      return okno.focus();
    }).then(function () {}, function () { /* system nie pozwolił przenieść okna na wierzch */ })
  ]));
}
self.addEventListener('push', naPush);
self.addEventListener('notificationclick', naKlik);
// przeglądarka wymieniła adres powiadomień: aplikacja zapisze nowy przy najbliższym otwarciu
self.addEventListener('pushsubscriptionchange', function () { powiedzOknom({ typ: 'subskrypcja' }); });
