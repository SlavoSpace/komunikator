#!/bin/bash
# ═══════════════════════════════════════════════════════════════════════════════
#  Kokpit Fabryki — dodatek „sygnał” 1.0 (sprawa S40, 23.12.2026): lampka Zigbee sterowana z aplikacji ZDZISŁAW
#  Uruchomienie na Kokpicie przez SSH (Termius), nie przy telewizorze:
#      curl -fsSLo sygnal.sh https://zdzislaw.dysza.app/kokpit/kokpit-sygnal-1.0.sh && sudo bash sygnal.sh
#  Co robi (ponowne uruchomienie jest bezpieczne: zostają hasła brokera, sieć Zigbee, klucz urządzenia i dołączone żarówki):
#   1. sprawdza moduł Home Assistant Connect ZBT-2 (USB),
#   2. instaluje Mosquitto i Node.js LTS (NodeSource — jak w instrukcji Zigbee2MQTT) z narzędziami do budowania,
#   3. ustawia broker: tylko na tym komputerze (127.0.0.1), bez gości, osobne hasła dla Zigbee2MQTT i dla kokpit-sygnal,
#   4. instaluje Zigbee2MQTT w /opt/zigbee2mqtt — ZBT-2: sterownik ember, 460800, rtscts; kanał 25; panel tylko na 127.0.0.1,
#   5. instaluje kokpit-sygnal (/opt/kokpit/bin) i usługi zigbee2mqtt i kokpit-sygnal, czeka na pierwszy start Zigbee2MQTT,
#   6. paruje Kokpit z aplikacją: kod z „sygnał parowanie” u ZDZISŁAWA (tylko Architekt).
#  Hasła losuje instalator; są tylko w plikach na tym komputerze (root albo konto usługi). Nic tajnego nie trafia na ekran.
# ═══════════════════════════════════════════════════════════════════════════════
set -euo pipefail
WERSJA=1.0
[ "$(id -u)" = 0 ] || { echo "Uruchom przez sudo: sudo bash $0"; exit 1; }
. /etc/os-release
[ "${ID:-}" = ubuntu ] || { echo "Ten instalator jest dla Ubuntu na Kokpicie."; exit 1; }
krok() { echo; echo "── $* ──"; }
losuj() { head -c 48 /dev/urandom | base64 | tr -dc 'A-Za-z0-9' | head -c 32; }
APT="apt-get -q -y -o DPkg::Lock::Timeout=600"
export DEBIAN_FRONTEND=noninteractive
Z2M=/opt/zigbee2mqtt
KAT=/etc/kokpit/sygnal
HASLA=/etc/mosquitto/kokpit-sygnal.hasla

krok "1/6 Moduł ZBT-2"
PORT=$(ls /dev/serial/by-id/ 2>/dev/null | grep -i 'ZBT-2' | head -1 || true)
if [ -z "$PORT" ]; then
  echo "Nie widzę modułu ZBT-2. Podłącz go kablem z pudełka (1,5 m) do gniazda USB Kokpitu — antena z dala od mini PC —"
  echo "i uruchom instalator jeszcze raz."
  exit 1
fi
PORT=/dev/serial/by-id/$PORT
echo "ZBT-2: $PORT"

krok "2/6 Pakiety: Mosquitto, Node.js LTS i narzędzia budowania"
$APT update
$APT install mosquitto mosquitto-clients git make g++ gcc libsystemd-dev python3 curl ca-certificates gnupg coreutils
if ! command -v node >/dev/null || [ "$(node -p 'process.versions.node.split(".")[0]')" -lt 22 ]; then
  curl -fsSL https://deb.nodesource.com/setup_lts.x -o /tmp/nodesource_setup.sh
  bash /tmp/nodesource_setup.sh
  $APT install nodejs
fi
command -v corepack >/dev/null || npm install -g corepack
corepack enable
echo "Node.js $(node --version)"

krok "3/6 Konta usług i broker (tylko ten komputer, z hasłami)"
id zigbee2mqtt >/dev/null 2>&1 || useradd --system --home-dir "$Z2M" --no-create-home --shell /usr/sbin/nologin zigbee2mqtt
usermod -aG dialout zigbee2mqtt
id kokpit-sygnal >/dev/null 2>&1 || useradd --system --home-dir /nonexistent --no-create-home --shell /usr/sbin/nologin kokpit-sygnal
install -d -m 0750 -o root -g kokpit-sygnal "$KAT" "$KAT/mqtt"
# hasła: dotychczasowe zostają (z plików, które ich używają), brakujące losuje instalator
HSYG=$(sed -n 's/^-P //p' "$KAT/mqtt/mosquitto_sub" 2>/dev/null | head -1 || true)
[ -n "$HSYG" ] || HSYG=$(losuj)
if [ -f "$Z2M/data/configuration.yaml" ]; then          # hasło Zigbee2MQTT z jego ustawień (z cudzysłowem albo bez — Zigbee2MQTT sam je przepisuje)
  HZ2M=$(sed -n "s/^  password: *['\"]\{0,1\}\([A-Za-z0-9]*\)['\"]\{0,1\} *$/\1/p" "$Z2M/data/configuration.yaml" | head -1)
  [ -n "$HZ2M" ] || { echo "Nie znalazłem hasła brokera w $Z2M/data/configuration.yaml — przerywam, żeby niczego nie rozstroić."; exit 1; }
else
  HZ2M=$(losuj)
fi
mosquitto_passwd -c -b "$HASLA" z2m "$HZ2M"
mosquitto_passwd -b "$HASLA" sygnal "$HSYG"
chown root:mosquitto "$HASLA"; chmod 0640 "$HASLA"
cat > /etc/mosquitto/conf.d/kokpit-sygnal.conf <<KONIEC
# Kokpit — sygnał (instalator $WERSJA): broker tylko dla Zigbee2MQTT i kokpit-sygnal, tylko na tym komputerze, z hasłami
listener 1883 127.0.0.1
allow_anonymous false
password_file $HASLA
KONIEC
for k in mosquitto_pub mosquitto_sub; do
  printf -- '# hasło brokera dla kokpit-sygnal (instalator %s)\n-h 127.0.0.1\n-p 1883\n-u sygnal\n-P %s\n' "$WERSJA" "$HSYG" > "$KAT/mqtt/$k"
  chown root:kokpit-sygnal "$KAT/mqtt/$k"; chmod 0640 "$KAT/mqtt/$k"
done
systemctl enable mosquitto >/dev/null 2>&1
systemctl restart mosquitto
echo "Mosquitto: 127.0.0.1:1883, konta z2m i sygnal"

krok "4/6 Zigbee2MQTT (pierwsze budowanie trwa kilka minut)"
if [ ! -d "$Z2M/.git" ]; then
  install -d -o zigbee2mqtt -g zigbee2mqtt "$Z2M"
  runuser -u zigbee2mqtt -- git clone --depth 1 https://github.com/Koenkk/zigbee2mqtt.git "$Z2M"
fi
cd "$Z2M"
runuser -u zigbee2mqtt -- env HOME="$Z2M" COREPACK_ENABLE_DOWNLOAD_PROMPT=0 pnpm install --frozen-lockfile
runuser -u zigbee2mqtt -- env HOME="$Z2M" COREPACK_ENABLE_DOWNLOAD_PROMPT=0 pnpm run build || echo "(Zigbee2MQTT zbuduje się przy pierwszym starcie)"
install -d -m 0750 -o zigbee2mqtt -g zigbee2mqtt "$Z2M/data"
if [ ! -f "$Z2M/data/configuration.yaml" ]; then
  cat > "$Z2M/data/configuration.yaml" <<KONIEC
# Kokpit Fabryki — Zigbee2MQTT (instalator kokpit-sygnal $WERSJA). Sieć Zigbee (klucz, PAN) losuje Zigbee2MQTT przy pierwszym starcie.
version: 4
homeassistant:
  enabled: false
mqtt:
  base_topic: zigbee2mqtt
  server: mqtt://127.0.0.1:1883
  user: z2m
  password: '$HZ2M'
  client_id: zigbee2mqtt
serial:
  port: $PORT
  adapter: ember
  baudrate: 460800
  rtscts: true
frontend:
  enabled: true
  host: 127.0.0.1
  port: 8080
availability:
  enabled: true
advanced:
  channel: 25
  network_key: GENERATE
  pan_id: GENERATE
  ext_pan_id: GENERATE
  log_level: info
  log_output:
    - console
KONIEC
else
  grep -q "^  port: $PORT\$" "$Z2M/data/configuration.yaml" || echo "Uwaga: w $Z2M/data/configuration.yaml jest inny port niż $PORT — zostawiam bez zmian."
fi
chown -R zigbee2mqtt:zigbee2mqtt "$Z2M"
chmod 0600 "$Z2M/data/configuration.yaml"
cat > /etc/systemd/system/zigbee2mqtt.service <<KONIEC
# Kokpit — sygnał (instalator $WERSJA)
[Unit]
Description=Zigbee2MQTT (Kokpit — sygnał)
After=network.target mosquitto.service
Wants=mosquitto.service

[Service]
Type=simple
User=zigbee2mqtt
Group=zigbee2mqtt
SupplementaryGroups=dialout
WorkingDirectory=$Z2M
Environment=NODE_ENV=production
Environment=HOME=$Z2M
Environment=COREPACK_ENABLE_DOWNLOAD_PROMPT=0
Environment=Z2M_ONBOARD_NO_SERVER=1
ExecStart=/usr/bin/env node index.js
Restart=always
RestartSec=10

[Install]
WantedBy=multi-user.target
KONIEC

krok "5/6 kokpit-sygnal"
install -d -m 0755 /opt/kokpit/bin
cat > /opt/kokpit/bin/kokpit-sygnal <<'KOKPIT_SYGNAL_KONIEC'
#!/usr/bin/python3
"""kokpit-sygnal — most między aplikacją ZDZISŁAW a lampkami Zigbee Kokpitu Fabryki (sprawa S40; wersja 1.0, 23.12.2026).

Co robi (usługa kokpit-sygnal.service, polecenie „praca”):
  • co 2 sekundy pyta bazę aplikacji (Supabase, funkcja zdzislaw_sygnal_mostek), jak mają świecić lampki tego Kokpitu,
    i w tym samym pytaniu mówi, co lampki naprawdę robią;
  • steruje żarówkami przez Zigbee2MQTT (broker Mosquitto na tym komputerze): „ON” — kolor i jasność z bazy, „OFF” — zgaszona;
  • po „ON” trzyma światło ciągłe przez tyle sekund, ile podaje baza (60), potem aż do „OFF” miga żarówką w rytmie z bazy
    (2 s zgaszona, 2 s świeci) — rytm liczy od chwili „ON” według zegara bazy, więc po restarcie miga dalej tak samo;
  • pytanie „gdzie KOD” w aplikacji: lampka świeci na niebiesko przez tyle sekund, ile podaje baza (60; każde nowe pytanie liczy
    od nowa); gdy w tym czasie świeci też czerwony sygnał — na zmianę niebieski i czerwony w rytmie migania (2 s / 2 s), potem
    czerwony sygnał dalej po swojemu;
  • czeka trasa: dopóki baza mówi, że eksport DYSZY (z niego plik dla Routific) czeka na wgranie trasy z Routific, lampka świeci
    na zielono; kilka barw naraz — na zmianę w rytmie migania (2 s / 2 s), czerwony co drugi raz (czerwony sygnał gaśnie
    w przerwach migania, a w nich świecą po kolei pozostałe barwy);
  • czeka na potwierdzenie od żarówki (stan publikowany przez Zigbee2MQTT po wykonaniu polecenia), ponawia polecenie, gdy go nie
    ma, i co minutę pyta żarówkę o stan (bez zmiany światła) — wie wtedy, czy żarówka ma prąd;
  • bez internetu albo bez bazy lampki zostają w ostatnim znanym stanie zadanym.
Polecenia dla człowieka (przez sudo): paruj <kod>, dolacz <lampka>, proba <lampka>, stan — opis w README.md.

Klucz urządzenia (64 znaki szesnastkowe) losuje to polecenie przy parowaniu i trzyma tylko w /etc/kokpit/sygnal/klucz
(root:kokpit-sygnal, 0640); baza zna tylko jego skrót SHA-256. Hasła do brokera są w plikach opcji mosquitto_pub i mosquitto_sub
(katalog z $XDG_CONFIG_HOME) — nie ma ich w poleceniach ani w dziennikach. Bez bibliotek spoza Pythona i bez AI.
"""
import json, os, queue, re, secrets, signal, subprocess, sys, threading, time, urllib.error, urllib.request

WERSJA = '1.0'
KATALOG = os.environ.get('KOKPIT_SYGNAL_KATALOG', '/etc/kokpit/sygnal')
USTAWIENIA = os.path.join(KATALOG, 'ustawienia.json')
KLUCZ = os.path.join(KATALOG, 'klucz')
STAN = os.environ.get('KOKPIT_SYGNAL_STAN', '/run/kokpit-sygnal/stan.json')


def teraz_iso():
    return time.strftime('%Y-%m-%d %H:%M:%S')


def log(*tekst):
    print(teraz_iso(), *tekst, flush=True)


# ───────────── ustawienia i klucz ─────────────
def wczytaj_ustawienia():
    with open(USTAWIENIA, encoding='utf-8') as f:
        u = json.load(f)
    if not str(u.get('supabase', '')).startswith('https://') and not os.environ.get('KOKPIT_SYGNAL_TEST'):
        raise SystemExit('ustawienia: adres bazy musi zaczynać się od https://')
    u.setdefault('mqtt', {}).setdefault('host', '127.0.0.1')
    u['mqtt'].setdefault('port', 1883)
    u.setdefault('temat', 'zigbee2mqtt')
    return u


def czytaj_klucz():
    try:
        with open(KLUCZ, encoding='ascii') as f:
            k = f.read().strip()
    except (FileNotFoundError, PermissionError):
        return None
    return k if len(k) == 64 and all(c in '0123456789abcdef' for c in k) else None


def zapisz_klucz(k):
    """zapis atomowy: plik obok, prawa 0640, grupa usługi — potem zamiana"""
    tmp = KLUCZ + '.nowy'
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o640)
    with os.fdopen(fd, 'w', encoding='ascii') as f:
        f.write(k + '\n')
    try:
        import grp
        os.chown(tmp, 0, grp.getgrnam('kokpit-sygnal').gr_gid)
    except (KeyError, PermissionError, ImportError):
        pass
    os.chmod(tmp, 0o640)
    os.replace(tmp, KLUCZ)


# ───────────── baza (Supabase: funkcje komunikatora jako anon — klucz strony; do tego klucz urządzenia) ─────────────
class BladBazy(Exception):
    def __init__(self, tekst, status=None, odmowa=False):
        super().__init__(tekst)
        self.status, self.odmowa = status, odmowa


def rpc(ust, funkcja, dane, czas=8):
    zad = urllib.request.Request(ust['supabase'].rstrip('/') + '/rest/v1/rpc/' + funkcja, data=json.dumps(dane).encode('utf-8'), method='POST',
                                 headers={'apikey': ust['klucz_strony'], 'Content-Type': 'application/json', 'Accept': 'application/json'})
    try:
        with urllib.request.urlopen(zad, timeout=czas) as odp:
            return json.loads(odp.read().decode('utf-8') or 'null')
    except urllib.error.HTTPError as e:
        try:
            tresc = json.loads(e.read().decode('utf-8') or '{}')
        except ValueError:
            tresc = {}
        tekst = str(tresc.get('message') or tresc.get('msg') or e.reason)
        raise BladBazy(tekst, e.code, e.code in (401, 403) or 'BRAK_DOSTEPU' in tekst)
    except (urllib.error.URLError, OSError, ValueError) as e:
        raise BladBazy(str(getattr(e, 'reason', e)))


# ───────────── broker (mosquitto_pub i mosquitto_sub) ─────────────
class Mqtt:
    """Publikacja przez mosquitto_pub, nasłuch przez mosquitto_sub (osobny proces, wznawiany po zerwaniu). Hasło brokera bierze
    się z pliku opcji klienta ($XDG_CONFIG_HOME/mosquitto_pub, …/mosquitto_sub) — nie przechodzi przez polecenie."""
    def __init__(self, ust, klient):
        self.host, self.port, self.klient, self.n = str(ust['mqtt']['host']), str(ust['mqtt']['port']), klient, 0

    def wyslij(self, temat, dane):
        self.n += 1
        tresc = dane if isinstance(dane, str) else json.dumps(dane, separators=(',', ':'))
        subprocess.run(['mosquitto_pub', '-h', self.host, '-p', self.port, '-i', '%s-p%d' % (self.klient, self.n), '-q', '1', '-t', temat, '-m', tresc],
                       check=True, timeout=10, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)

    def sluchaj(self, tematy, kolejka, stop):
        """wątek: każda wiadomość jako (temat, treść) w kolejce; zerwane połączenie — (None, None), potem wznowienie po 2 s"""
        def petla():
            while not stop.is_set():
                try:
                    p = subprocess.Popen(['stdbuf', '-oL', 'mosquitto_sub', '-h', self.host, '-p', self.port, '-i', self.klient + '-s', '-k', '30', '-q', '1', '-v']
                                         + sum((['-t', t] for t in tematy), []), stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                                         text=True, encoding='utf-8', errors='replace')
                except OSError as e:
                    log('broker: nie uruchomię mosquitto_sub:', e)
                    kolejka.put((None, None)); stop.wait(5); continue
                self.proces = p
                for linia in p.stdout:
                    temat, _, tresc = linia.rstrip('\n').partition(' ')
                    if temat:
                        kolejka.put((temat, tresc))
                    if stop.is_set():
                        break
                try:
                    p.kill()
                except OSError:
                    pass
                p.wait()
                kolejka.put((None, None))
                stop.wait(2)
        w = threading.Thread(target=petla, daemon=True)
        w.start()
        return w


def rytm(x):
    """rytm lampki z odpowiedzi bazy: (ciągłe, świeci, zgaszona) w sekundach albo None (lampka nie miga albo zła postać)"""
    c, wl, wyl = x.get('ciagle'), x.get('miga_wl'), x.get('miga_wyl')
    if not all(type(v) is int for v in (c, wl, wyl)) or not (0 <= c <= 3600 and 1 <= wl <= 60 and 1 <= wyl <= 60):
        return None
    return (c, wl, wyl)


def miganie(x):
    """rytm migania z odpowiedzi bazy: (świeci, zgaszona) w sekundach; zła postać — (2, 2)"""
    wl, wyl = x.get('miga_wl'), x.get('miga_wyl')
    return (wl, wyl) if type(wl) is int and type(wyl) is int and 1 <= wl <= 60 and 1 <= wyl <= 60 else (2, 2)


def odczytaj(tresc):
    try:
        return json.loads(tresc)
    except (TypeError, ValueError):
        return tresc


# ───────────── most: lampki z bazy ↔ żarówki w Zigbee2MQTT ─────────────
KOLOR = re.compile(r'^#[0-9A-F]{6}$')


class Lampa:
    def od_nowa(self):
        """stan zadany jeszcze raz: polecenie od nowa, bez potwierdzenia, bez zmian planu w toku"""
        self.potw, self.wyslano, self.proby, self.zmienny, self.zm_czeka, self.zm_bez = None, None, 0, False, None, 0

    def __init__(self, id):
        self.id = id
        self.z2m = None
        self.cel = None         # (zmiana, wlaczona, kolor, jasnosc) — stan zadany z bazy (czerwony sygnał)
        self.potw = None        # numer zmiany, którą żarówka wykonała (None — nie wiem)
        self.fakt = None        # co żarówka robi według ostatniego stanu z Zigbee2MQTT (świeci / zgaszona)
        self.wyslano = None     # (zmiana, wlaczona) ostatniego polecenia dla stanu zadanego
        self.ost = None         # (świeci, barwa) — co ostatnio kazałem żarówce
        self.kiedy = 0.0        # chwila ostatniego polecenia
        self.proby = 0          # ile poleceń dla tego celu bez potwierdzenia
        self.dostepna = None
        self.blad = None        # None | 'nie_ma' | 'nie_odpowiada'
        self.spr = 0.0          # chwila ostatniego pytania o stan (get)
        self.spr_czeka = None   # chwila pytania, na które czekam na odpowiedź
        self.rytm = None        # (ciągłe s, świeci s, zgaszona s) — rytm czerwonego sygnału; None — nie miga
        self.miga = (2, 2)      # (świeci s, zgaszona s) — rytm migania (także niebiesko-czerwonego)
        self.start = None       # chwila „ON” (zegar tego komputera, time.monotonic) wyliczona z „od” z bazy
        self.start_zmiana = None
        self.start_niep = None  # niepewność tej chwili (s): pół czasu pytania, z którego ją wyliczyłem
        self.pyt_do = None      # pytanie „gdzie”: do kiedy barwa pytania (time.monotonic); None — nie świeci
        self.pyt_od = None
        self.pyt_niep = None
        self.pyt_kolor = '#0000FF'
        self.pyt_teraz = False  # czy w ostatnim kroku świeciła barwa pytania (do dziennika: koniec pytania)
        self.trasa = False      # czeka trasa (według bazy): barwa trasy, dopóki baza tak mówi
        self.trasa_kolor = '#00FF00'
        self.trasa_od = None    # od kiedy (time.monotonic) — tylko zapasowa kotwica rytmu, gdy nie ma chwili „ON”
        self.rodzaj = 'stale'   # co żarówka teraz pokazuje: stale | miga | pytanie | kilka (do dziennika: jedno zdanie na zmianę)
        self.barwy = ()         # barwy na zmianę przy kilku naraz, po kolei (do dziennika)
        self.zmienny = False    # plan zmienia się z czasem (miganie, pytanie) — polecenia przy każdej zmianie, bez pytań o stan
        self.zm_czeka = None    # chwila ostatniej zmiany planu, która czeka na potwierdzenie
        self.zm_bez = 0         # ile zmian planu z rzędu bez potwierdzenia


class Most:
    POTW = 8.0         # s: tyle czekam na potwierdzenie polecenia
    PROBY = 3          # tyle poleceń z rzędu bez potwierdzenia — potem „żarówka nie odpowiada” i ponowienia co PONOW
    PONOW = 30.0
    SPRAWDZ = 60.0     # s: co tyle pytam żarówkę o stan (bez zmiany światła)
    ODP = 10.0         # s: tyle czekam na odpowiedź na pytanie o stan
    KOTWICA = 1.5      # s: o tyle (ponad niepewności) musi się rozjechać chwila z nowej odpowiedzi bazy („ON”, koniec pytania), żebym
                       # uznał ją za inną; dokładniejsza odpowiedź (krótsze pytanie) poprawia chwilę bez tego progu
    DOKL = 0.02        # s: o tyle mniejsza niepewność, żeby poprawić chwilę
    BEZ_MOSTU = 10.0   # s: tyle po starcie czekam na stan Zigbee2MQTT z brokera — potem „offline” (np. Zigbee2MQTT nigdy nie ruszył)

    def __init__(self, wyslij, temat='zigbee2mqtt', dziennik=log):
        self.wyslij, self.temat, self.log = wyslij, temat, dziennik
        self.lampy = {}
        self.zigbee = None            # 'online' | 'offline' | 'brak' (brak połączenia z brokerem); None — jeszcze nie wiem (zaraz po
                                      # starcie: do bazy idzie wtedy „nie wiem” i baza zostawia ostatni znany stan — bez fałszywego alarmu)
        self.poczatek = None          # chwila pierwszego kroku (time.monotonic)
        self.urzadzenia = None        # nazwy żarówek znane Zigbee2MQTT (None — jeszcze nie wiem)

    # odpowiedź bazy → stan zadany lampek; zwraca odstęp następnego pytania (s). teraz — chwila, w której baza liczyła odpowiedź
    # (time.monotonic: środek pytania), rtt — ile trwało pytanie (s): chwile z bazy („ON”, koniec pytania „gdzie”) mają niepewność
    # pół pytania; odpowiedź z krótszego pytania poprawia je (po zatorze w sieci rytm wraca do zegara bazy)
    def z_bazy(self, odp, teraz=None, rtt=None):
        lista = odp.get('lampy') if isinstance(odp, dict) else None
        if not isinstance(lista, list):
            return 2
        niep = rtt / 2.0 if type(rtt) in (int, float) and rtt >= 0 else None
        widziane = set()
        for x in lista:
            if not isinstance(x, dict) or not isinstance(x.get('id'), str) or not isinstance(x.get('z2m'), str):
                continue
            l = self.lampy.get(x['id']) or Lampa(x['id'])
            self.lampy[x['id']] = l
            widziane.add(x['id'])
            if l.z2m != x['z2m']:
                l.z2m, l.fakt, l.dostepna, l.blad, l.ost = x['z2m'], None, None, None, None
                l.od_nowa()
            cel = (int(x.get('zmiana') or 0), bool(x.get('wlaczona')), str(x.get('kolor') or '#FF0000'), int(x.get('jasnosc') or 254))
            l.rytm, l.miga = rytm(x), miganie(x)
            od = x.get('od')
            if teraz is None or type(od) not in (int, float) or od < 0:
                l.start = l.start_zmiana = l.start_niep = None
            else:
                k = teraz - od                     # drobne różnice (czas pytania) nie przesuwają rytmu; dokładniejsza odpowiedź — tak
                if l.start is None or l.start_zmiana != cel[0] or abs(k - l.start) > self.KOTWICA + (l.start_niep or 0) + (niep or 0) \
                        or (niep is not None and (l.start_niep is None or niep + self.DOKL < l.start_niep)):
                    l.start, l.start_zmiana, l.start_niep = k, cel[0], niep
            # pytanie „gdzie”: barwa pytania przez „pytanie_za” sekund (zegar bazy)
            l.pyt_kolor = x['pytanie_kolor'] if isinstance(x.get('pytanie_kolor'), str) and KOLOR.match(x['pytanie_kolor']) else '#0000FF'
            za = x.get('pytanie_za')
            if teraz is None or type(za) not in (int, float) or za <= 0:
                l.pyt_do = l.pyt_od = l.pyt_niep = None
            else:
                k = teraz + za                     # nowe okno albo nowe pytanie (wyraźnie inny koniec) — albo dokładniejsza odpowiedź
                nowe = l.pyt_do is None or teraz >= l.pyt_do or abs(k - l.pyt_do) > self.KOTWICA + (l.pyt_niep or 0) + (niep or 0)
                if nowe or (niep is not None and (l.pyt_niep is None or niep + self.DOKL < l.pyt_niep)):
                    if l.pyt_do is None or teraz >= l.pyt_do:
                        l.pyt_od = teraz
                    if nowe:
                        self.log('lampka %s: pytanie „gdzie” — %s przez %d s' % (l.id, l.pyt_kolor, round(za)))
                    l.pyt_do, l.pyt_niep = k, niep
            # czeka trasa: barwa trasy, dopóki baza mówi „tak” (eksport DYSZY bez wgranej trasy z Routific; brak pola — „nie”)
            l.trasa_kolor = x['trasa_kolor'] if isinstance(x.get('trasa_kolor'), str) and KOLOR.match(x['trasa_kolor']) else '#00FF00'
            trasa = x.get('trasa_czeka') is True
            if trasa != l.trasa:
                self.log('lampka %s: %s' % (l.id, 'czeka trasa — %s, aż trasa zostanie wgrana' % l.trasa_kolor if trasa else 'trasa wgrana — koniec czekania'))
                l.trasa, l.trasa_od = trasa, (teraz if trasa else None)
            if cel != l.cel:
                if l.cel is not None:
                    self.log('lampka %s: %s (zmiana %d)' % (l.id, 'ON' if cel[1] else 'OFF', cel[0]))
                if l.cel is None or (cel[0], cel[1]) != (l.cel[0], l.cel[1]):
                    l.proby, l.zmienny, l.zm_czeka, l.zm_bez = 0, False, None, 0
                l.cel = cel
                if l.potw is not None and l.dostepna is not False and l.ost is not None and l.fakt == l.ost[0] \
                        and l.ost == self.plan(l, teraz if teraz is not None else 0.0):
                    l.potw = cel[0]       # żarówka już robi to, co ma (np. „OFF” i „ON” szybko po sobie)
        for id in list(self.lampy):
            if id not in widziane:
                del self.lampy[id]
        try:
            return min(30.0, max(1.0, float(odp.get('odstep') or 2)))
        except (TypeError, ValueError):
            return 2.0

    # co Kokpit wie o lampkach — p_stan do bazy (czerwony sygnał: lampka, która po „ON” miga albo na zmianę z barwą pytania,
    # „świeci”; po „OFF” z barwą pytania — „nie świeci”: robi to, co ma)
    def do_bazy(self):
        lampy = {}
        for l in self.lampy.values():
            w = None if l.potw is None else (l.cel[1] if l.cel is not None and l.potw == l.cel[0] else l.fakt)
            lampy[l.id] = {'zmiana': l.potw, 'wlaczona': w, 'dostepna': l.dostepna, 'blad': l.blad}
        return {'wersja': WERSJA, 'zigbee': self.zigbee, 'lampy': lampy}

    # miganie czerwonego sygnału: co żarówka ma robić w tej chwili — True (świecić) albo False (być zgaszona); None — nie miga
    # (światło ciągłe, lampka zgaszona, bez rytmu albo bez chwili „ON”). Po „ON” przez „ciągłe” sekund światło ciągłe, potem
    # cykle: najpierw „zgaszona” sekund bez światła, potem „świeci” sekund światła.
    def faza(self, l, teraz):
        if l.cel is None or not l.cel[1] or l.rytm is None or l.start is None:
            return None
        ciagle, wl, wyl = l.rytm
        t = teraz - l.start - ciagle
        if t < 0:
            return None
        return t % (wl + wyl) >= wyl

    def pytanie(self, l, teraz):
        return l.pyt_do is not None and teraz < l.pyt_do

    # co lampka ma pokazać w tej chwili: (czerwony sygnał po „ON”, pytanie „gdzie”, czeka trasa)
    def _skladniki(self, l, teraz):
        return bool(l.cel and l.cel[1]), self.pytanie(l, teraz), bool(l.trasa)

    # plan żarówki w chwili teraz: (świeci, barwa) — barwa None przy zgaszonej. Czerwony sygnał sam: światło ciągłe, po „ciągłe”
    # sekundach miganie; jedna inna barwa sama (pytanie „gdzie” — niebieska do końca okna, czeka trasa — zielona, dopóki baza tak
    # mówi): światło ciągłe tą barwą. Kilka naraz — na zmianę w rytmie migania: z czerwonym sygnałem czerwień świeci w fazach
    # świecenia, a w przerwach po kolei pozostałe barwy (pytanie, trasa — czerwony co drugi raz), w jednym rytmie z miganiem
    # czerwonego sygnału (od chwili „ON” według zegara bazy); bez czerwonego — barwa pytania i barwa trasy na zmianę (najpierw
    # pytanie), w rytmie liczonym od końca pytania według bazy (ta sama chwila dla strony i dla Kokpitu).
    def plan(self, l, teraz):
        czerwony, pytanie, trasa = self._skladniki(l, teraz)
        inne = ([l.pyt_kolor] if pytanie else []) + ([l.trasa_kolor] if trasa else [])
        wl, wyl = l.miga
        if czerwony and inne:
            if l.start is not None:
                baza = l.start + (l.rytm[0] if l.rytm else 0)
            else:
                baza = (l.pyt_od if pytanie else l.trasa_od) or 0.0
            k, r = divmod(teraz - baza, wl + wyl)
            return (True, inne[int(k) % len(inne)]) if r < wyl else (True, l.cel[2])
        if pytanie and trasa:
            return (True, l.pyt_kolor) if (teraz - l.pyt_do) % (wl + wyl) < wyl else (True, l.trasa_kolor)
        if inne:
            return (True, inne[0])
        if czerwony:
            return (True, l.cel[2]) if self.faza(l, teraz) is not False else (False, None)
        return (False, None)

    # barwy na zmianę, po kolei — przy dwóch i więcej naraz (do dziennika); jedna — pusta krotka
    def _kolejka(self, l, teraz):
        czerwony, pytanie, trasa = self._skladniki(l, teraz)
        inne = ([l.pyt_kolor] if pytanie else []) + ([l.trasa_kolor] if trasa else [])
        if czerwony and inne:
            return tuple(b for x in inne for b in (x, l.cel[2]))
        return tuple(inne) if len(inne) == 2 else ()

    def _rodzaj(self, l, teraz):
        czerwony, pytanie, trasa = self._skladniki(l, teraz)
        if czerwony + pytanie + trasa >= 2:
            return 'kilka'
        return 'pytanie' if pytanie else 'miga' if self.faza(l, teraz) is not None else 'stale'

    @staticmethod
    def _wylicz(x):
        x = list(x)
        return x[0] if len(x) == 1 else ', '.join(x[:-1]) + ' i ' + x[-1]

    def _lampa_z2m(self, nazwa):
        for l in self.lampy.values():
            if l.z2m == nazwa:
                return l
        return None

    # wiadomość z brokera (temat None — zerwane połączenie z brokerem)
    def wiadomosc(self, temat, tresc, teraz):
        if temat is None:
            if self.zigbee != 'brak':
                self.log('broker: połączenie zerwane')
            self.zigbee = 'brak'
            return
        b = self.temat + '/'
        if not temat.startswith(b):
            return
        reszta, dane = temat[len(b):], odczytaj(tresc)
        if reszta == 'bridge/state':
            st = dane.get('state') if isinstance(dane, dict) else dane
            nowy = 'online' if st == 'online' else 'offline'
            if nowy != self.zigbee:
                self.log('Zigbee2MQTT:', nowy)
                if nowy == 'online':
                    for l in self.lampy.values():
                        l.od_nowa()                                   # po starcie Zigbee2MQTT polecenie idzie od nowa
            self.zigbee = nowy
            return
        if reszta == 'bridge/devices':
            if isinstance(dane, list):
                self.urzadzenia = {d.get('friendly_name') for d in dane if isinstance(d, dict) and d.get('type') != 'Coordinator'
                                   and not d.get('disabled') and d.get('interview_state', 'SUCCESSFUL' if d.get('interview_completed', True) else 'PENDING') == 'SUCCESSFUL'}
            return
        if reszta.startswith('bridge/'):
            return
        if reszta.endswith('/availability'):
            l = self._lampa_z2m(reszta[:-len('/availability')])
            if l:
                st = dane.get('state') if isinstance(dane, dict) else dane
                if st == 'offline':
                    if l.dostepna is not False:
                        self.log('lampka %s: żarówka nie odpowiada (Zigbee2MQTT)' % l.id)
                    l.dostepna, l.blad = False, 'nie_odpowiada'
                elif st == 'online':
                    if l.dostepna is False:
                        self.log('lampka %s: żarówka znów odpowiada' % l.id)
                        l.od_nowa()                                   # po powrocie prądu stan zadany jeszcze raz
                    l.dostepna, l.blad = True, None
            return
        if '/' in reszta:
            return                                 # …/set, …/get i inne — nie stan żarówki
        l = self._lampa_z2m(reszta)
        if not l or not isinstance(dane, dict) or dane.get('state') not in ('ON', 'OFF'):
            return
        fakt = dane['state'] == 'ON'
        l.fakt, l.dostepna, l.blad, l.spr_czeka, l.spr = fakt, True, None, None, teraz
        if l.cel is None:
            return
        if l.potw != l.cel[0]:
            # potwierdzenie stanu zadanego: żarówka robi to, co jej kazałem; zgaszona — także bez polecenia (po starcie)
            if (l.ost is not None and fakt == l.ost[0]) or (l.ost is None and not fakt and self.plan(l, teraz) == (False, None)):
                self.log('lampka %s: %s — potwierdzone (zmiana %d)' % (l.id, 'świeci' if fakt else 'zgaszona', l.cel[0]))
                l.potw, l.proby = l.cel[0], 0
                if l.ost is None:
                    l.ost = (False, None)
            return
        if l.zmienny:
            if l.zm_czeka is not None and fakt == l.ost[0]:  # potwierdzona zmiana planu (spóźnione potwierdzenie poprzedniej — bez znaczenia)
                l.zm_czeka, l.zm_bez = None, 0
            return
        if l.ost is not None and fakt != l.ost[0]:
            self.log('lampka %s: żarówka odeszła od stanu zadanego — ponawiam' % l.id)
            l.od_nowa()

    def _komenda(self, l, plan):
        if plan[0]:
            return {'state': 'ON', 'color': {'hex': plan[1]}, 'brightness': l.cel[3], 'transition': 0}
        return {'state': 'OFF', 'transition': 0}

    # jeden krok: polecenia, ponowienia i pytania o stan
    def krok(self, teraz):
        if self.poczatek is None:
            self.poczatek = teraz
        if self.zigbee is None and teraz - self.poczatek >= self.BEZ_MOSTU:
            self.log('Zigbee2MQTT nie zgłasza stanu w brokerze — offline')
            self.zigbee = 'offline'
        for l in self.lampy.values():
            if l.cel is None or not l.z2m:
                continue
            if self.urzadzenia is not None and l.z2m not in self.urzadzenia:
                if l.blad != 'nie_ma':
                    self.log('lampka %s: żarówki „%s” nie ma w Zigbee2MQTT — dołącz ją: sudo kokpit-sygnal dolacz %s' % (l.id, l.z2m, l.id))
                l.blad, l.dostepna, l.fakt, l.ost = 'nie_ma', None, None, None
                l.od_nowa()
                continue
            if l.blad == 'nie_ma':
                l.blad = None
            if self.zigbee != 'online':
                continue
            cel, plan = (l.cel[0], l.cel[1]), self.plan(l, teraz)
            rodzaj, barwy = self._rodzaj(l, teraz), self._kolejka(l, teraz)
            czerwony, pytanie, trasa = self._skladniki(l, teraz)
            if l.pyt_teraz and not pytanie:
                self.log('lampka %s: koniec pytania „gdzie”' % l.id)
            if rodzaj != l.rodzaj or barwy != l.barwy:
                if rodzaj == 'miga':
                    self.log('lampka %s: miga — %d s zgaszona, %d s świeci' % (l.id, l.rytm[2], l.rytm[1]))
                elif rodzaj == 'kilka':
                    co = [x for x, b in (('sygnał', czerwony), ('pytanie „gdzie”', pytanie), ('czeka trasa', trasa)) if b]
                    self.log('lampka %s: %s naraz — na zmianę %s' % (l.id, self._wylicz(co), self._wylicz(barwy)))
            l.rodzaj, l.barwy, l.pyt_teraz = rodzaj, barwy, pytanie
            if l.potw != l.cel[0]:
                if l.wyslano != cel:                                       # nowy stan zadany — polecenie od razu
                    self._wyslij(l.z2m + '/set', self._komenda(l, plan))
                    l.wyslano, l.kiedy, l.proby, l.ost = cel, teraz, 1, plan
                elif l.proby >= self.PROBY and teraz - l.kiedy >= self.POTW and l.blad != 'nie_odpowiada':
                    self.log('lampka %s: żarówka nie potwierdza — ponawiam co %d s' % (l.id, self.PONOW))
                    l.blad, l.dostepna = 'nie_odpowiada', False
                elif teraz - l.kiedy >= (self.PONOW if l.proby >= self.PROBY else self.POTW):
                    self._wyslij(l.z2m + '/set', self._komenda(l, plan))
                    l.kiedy, l.proby, l.ost = teraz, l.proby + 1, plan
                continue
            # stan potwierdzony. Zmiana planu (miganie, pytanie „gdzie”, koniec któregoś) — polecenie od razu, bez pytań o stan
            # (każda zmiana ma własne potwierdzenie); trzy zmiany z rzędu bez potwierdzenia albo ostatnia bez potwierdzenia przez
            # 8 s — żarówka nie odpowiada, dalej jak przy każdym niepotwierdzonym poleceniu (ponowienia, potem co 30 s)
            if plan != l.ost:
                if l.dostepna is False:            # Zigbee2MQTT: żarówka nie odpowiada — czekam na jej powrót (availability)
                    continue
                if l.zm_czeka is not None:
                    l.zm_bez += 1
                if l.zm_bez >= self.PROBY:
                    self.log('lampka %s: żarówka nie potwierdza zmian światła — ponawiam co %d s' % (l.id, self.PONOW))
                    l.blad, l.dostepna = 'nie_odpowiada', False
                    l.od_nowa()
                    continue
                self._wyslij(l.z2m + '/set', self._komenda(l, plan))
                l.ost, l.zm_czeka, l.spr_czeka, l.zmienny = plan, teraz, None, True
                continue
            if l.zm_czeka is not None and teraz - l.zm_czeka >= self.POTW:
                self.log('lampka %s: żarówka nie potwierdza zmiany światła — ponawiam' % l.id)
                l.od_nowa()
                continue
            if rodzaj != 'stale':
                continue                           # w czasie migania i pytania — bez pytań o stan
            if l.zmienny:
                if l.zm_czeka is not None:
                    continue                       # czekam na potwierdzenie ostatniej zmiany
                l.zmienny, l.zm_bez = False, 0     # plan znów stały i potwierdzony — wracają pytania o stan
            # stan potwierdzony: co minutę pytanie o stan; brak odpowiedzi — żarówka nie odpowiada
            if l.spr_czeka is not None and teraz - l.spr_czeka >= self.ODP:
                if l.dostepna is not False:
                    self.log('lampka %s: żarówka nie odpowiada na pytanie o stan' % l.id)
                l.dostepna, l.blad, l.spr_czeka = False, 'nie_odpowiada', None
                l.od_nowa()
                continue
            if l.spr_czeka is None and teraz - l.spr >= self.SPRAWDZ:
                self._wyslij(l.z2m + '/get', {'state': ''})
                l.spr = l.spr_czeka = teraz

    def _wyslij(self, temat, dane):
        try:
            self.wyslij(self.temat + '/' + temat, dane)
        except (subprocess.SubprocessError, OSError) as e:
            self.log('broker: nie wysłałem %s: %s' % (temat, e))


# ───────────── usługa ─────────────
def praca():
    ust = wczytaj_ustawienia()
    mq = Mqtt(ust, 'kokpit-sygnal')
    most = Most(mq.wyslij, ust['temat'])
    kolejka, stop = queue.Queue(), threading.Event()
    signal.signal(signal.SIGTERM, lambda *a: stop.set())
    t = ust['temat']
    mq.sluchaj([t + '/bridge/state', t + '/bridge/devices', t + '/+', t + '/+/availability'], kolejka, stop)
    # pytania do bazy w osobnym wątku: miganie żarówki nie czeka na odpowiedź bazy (stan mostu zmienia tylko ta pętla)
    pytania, odpowiedzi = queue.Queue(), queue.Queue()

    def baza():
        while not stop.is_set():
            try:
                klucz, stan_lampek, wyslane = pytania.get(timeout=0.5)
            except queue.Empty:
                continue
            try:
                odpowiedzi.put((rpc(ust, 'zdzislaw_sygnal_mostek', {'p_klucz': klucz, 'p_stan': stan_lampek}), None, wyslane, time.monotonic()))
            except BladBazy as e:
                odpowiedzi.put((None, e, wyslane, time.monotonic()))
    threading.Thread(target=baza, daemon=True).start()
    log('kokpit-sygnal %s: start' % WERSJA)
    nastepne, bez_klucza, bledy, ost_blad, w_toku = 0.0, False, 0, '', False
    while not stop.is_set():
        try:
            while True:
                temat, tresc = kolejka.get(timeout=0.05)
                most.wiadomosc(temat, tresc, time.monotonic())
        except queue.Empty:
            pass
        try:
            while True:
                odp, e, wyslane, przyszla = odpowiedzi.get_nowait()
                w_toku = False
                if e is None:
                    odstep = most.z_bazy(odp, (wyslane + przyszla) / 2, przyszla - wyslane)   # chwila, w której baza liczyła „od”, i czas pytania
                    if bledy:
                        log('baza: znów odpowiada')
                    bledy, ost_blad, nastepne = 0, '', wyslane + odstep
                    zapisz_stan(most, True, '')
                else:
                    bledy += 1
                    tekst = ('Kokpit nie jest sparowany z aplikacją (odmowa bazy) — sudo kokpit-sygnal paruj <kod>' if e.odmowa else 'baza: ' + str(e))
                    if tekst != ost_blad:
                        log(tekst)
                    ost_blad = tekst
                    nastepne = przyszla + (30 if e.odmowa else min(30, 2 ** min(bledy, 5)))
                    zapisz_stan(most, False, tekst)
        except queue.Empty:
            pass
        teraz = time.monotonic()
        if not w_toku and teraz >= nastepne:
            klucz = czytaj_klucz()
            if not klucz:
                if not bez_klucza:
                    log('brak klucza urządzenia — sparuj Kokpit: sudo kokpit-sygnal paruj <kod z „sygnał parowanie”>')
                bez_klucza, nastepne = True, teraz + 10
            else:
                bez_klucza, w_toku = False, True
                pytania.put((klucz, most.do_bazy(), teraz))
        most.krok(time.monotonic())
    log('kokpit-sygnal: koniec')


def zapisz_stan(most, baza_ok, blad):
    try:
        os.makedirs(os.path.dirname(STAN), exist_ok=True)
        tmp = STAN + '.nowy'
        with open(tmp, 'w', encoding='utf-8') as f:
            json.dump({'czas': teraz_iso(), 'wersja': WERSJA, 'baza': baza_ok, 'blad': blad, 'zigbee': most.zigbee,
                       'lampy': {l.id: {'z2m': l.z2m, 'cel': list(l.cel) if l.cel else None, 'potwierdzona': l.potw, 'swieci': l.fakt, 'miga': l.rodzaj in ('miga', 'kilka'),
                                        'pytanie': l.pyt_teraz, 'trasa': l.trasa, 'barwy': list(l.barwy),
                                        'rytm': list(l.rytm) if l.rytm else None, 'dostepna': l.dostepna, 'klopot': l.blad}
                                 for l in most.lampy.values()}}, f, ensure_ascii=False)
        os.replace(tmp, STAN)
    except OSError:
        pass


# ───────────── polecenia dla człowieka ─────────────
def paruj(kod):
    kod = ''.join(c for c in str(kod) if c.isdigit())
    if len(kod) != 8:
        raise SystemExit('Kod ma 8 cyfr — weź go z aplikacji: napisz u ZDZISŁAWA „sygnał parowanie”.')
    ust = wczytaj_ustawienia()
    nowy = secrets.token_hex(32)
    try:
        odp = rpc(ust, 'zdzislaw_sygnal_paruj', {'p_kod': kod, 'p_klucz': nowy, 'p_wersja': WERSJA})
    except BladBazy as e:
        raise SystemExit('Baza nie odpowiedziała (%s). Sprawdź internet i spróbuj jeszcze raz.' % e)
    if not isinstance(odp, dict) or not odp.get('ok'):
        raise SystemExit('Kod nie pasuje albo już nie jest ważny. Napisz u ZDZISŁAWA „sygnał parowanie” po nowy kod.')
    zapisz_klucz(nowy)
    nazwy = ', '.join(l.get('nazwa', l.get('id', '')) for l in odp.get('lampy') or [])
    print('Kokpit sparowany: %s. Lampki: %s.' % (odp.get('mostek', {}).get('nazwa', ''), nazwy or 'żadnej'))
    print('Usługa sama weźmie nowy klucz (w ciągu kilku sekund).')


def lampy_z_bazy(ust):
    klucz = czytaj_klucz()
    if not klucz:
        return None
    try:
        return rpc(ust, 'zdzislaw_sygnal_mostek', {'p_klucz': klucz, 'p_stan': {}}).get('lampy') or []
    except (BladBazy, AttributeError):
        return None


def z2m_lampy(ust, nazwa):
    for l in lampy_z_bazy(ust) or []:
        if nazwa in (l.get('id'), l.get('z2m')):
            return l.get('z2m')
    return nazwa if nazwa and all(c.islower() or c.isdigit() or c == '_' for c in nazwa) else None


class Nasluch:
    """krótki nasłuch dla poleceń człowieka: mosquitto_sub w tle, wiadomości w kolejce"""
    def __init__(self, ust, tematy):
        self.kolejka, self.stop = queue.Queue(), threading.Event()
        Mqtt(ust, 'kokpit-sygnal-cli').sluchaj(tematy, self.kolejka, self.stop)

    def czekaj(self, warunek, sekund):
        koniec = time.monotonic() + sekund
        while time.monotonic() < koniec:
            try:
                temat, tresc = self.kolejka.get(timeout=0.2)
            except queue.Empty:
                continue
            if temat is not None:
                w = warunek(temat, odczytaj(tresc))
                if w:
                    return w
        return None

    def koniec(self):
        self.stop.set()


def dolacz(nazwa):
    ust = wczytaj_ustawienia()
    z2m = z2m_lampy(ust, nazwa)
    if not z2m:
        raise SystemExit('Nie znam lampki „%s”.' % nazwa)
    t, mq = ust['temat'], Mqtt(ust, 'kokpit-sygnal-cli')
    n = Nasluch(ust, [t + '/bridge/state', t + '/bridge/devices', t + '/bridge/event', t + '/bridge/response/#'])
    try:
        if not n.czekaj(lambda tm, d: tm == t + '/bridge/state' and (d.get('state') if isinstance(d, dict) else d) == 'online', 10):
            raise SystemExit('Zigbee2MQTT nie działa. Sprawdź: systemctl status zigbee2mqtt')
        urz = n.czekaj(lambda tm, d: d if tm == t + '/bridge/devices' and isinstance(d, list) else None, 5) or []
        if any(isinstance(d, dict) and d.get('friendly_name') == z2m for d in urz):
            print('Żarówka „%s” jest już dołączona. Chcesz w jej miejsce dołączyć inną? Najpierw usuń starą:' % z2m)
            print('  sudo kokpit-sygnal usun %s' % z2m)
            return
        mq.wyslij(t + '/bridge/request/permit_join', {'time': 254})
        print('Dołączanie otwarte na 4 minuty. Wkręć nową żarówkę i włącz lampkę (nowa żarówka Hue dołącza sama).')
        print('Czekam…', flush=True)
        ev = n.czekaj(lambda tm, d: d if tm == t + '/bridge/event' and isinstance(d, dict) and d.get('type') == 'device_interview'
                      and isinstance(d.get('data'), dict) and d['data'].get('status') in ('successful', 'failed') else None, 250)
        if not ev:
            raise SystemExit('W 4 minuty nie dołączyła żadna żarówka. Wyłącz lampkę na 5 sekund, włącz i spróbuj jeszcze raz.')
        d = ev['data']
        if d.get('status') != 'successful' or not d.get('supported'):
            raise SystemExit('Urządzenie %s dołączyło, ale Zigbee2MQTT go nie zna albo rozpoznanie się nie udało.' % d.get('ieee_address'))
        opis = d.get('definition') or {}
        print('Dołączyła: %s %s (%s).' % (opis.get('vendor', ''), opis.get('model', ''), opis.get('description', '')))
        mq.wyslij(t + '/bridge/request/device/rename', {'from': d.get('ieee_address'), 'to': z2m, 'homeassistant_rename': False})
        r = n.czekaj(lambda tm, x: x if tm == t + '/bridge/response/device/rename' and isinstance(x, dict) else None, 15)
        if not r or r.get('status') != 'ok':
            raise SystemExit('Nie nadałem nazwy „%s”: %s' % (z2m, (r or {}).get('error', 'brak odpowiedzi')))
        mq.wyslij(t + '/' + z2m + '/set', {'power_on_behavior': 'previous'})
        mq.wyslij(t + '/' + z2m + '/set', {'effect': 'blink'})
        print('Gotowe: żarówka nazywa się „%s” i właśnie mrugnęła. Po zaniku prądu wraca do poprzedniego stanu.' % z2m)
        print('Sprawdź w aplikacji: napisz u ZDZISŁAWA „sygnał %s” i naciśnij ON.' % nazwa)
    finally:
        try:
            mq.wyslij(t + '/bridge/request/permit_join', {'time': 0})
        except (subprocess.SubprocessError, OSError):
            pass
        n.koniec()


def usun(nazwa):
    ust = wczytaj_ustawienia()
    z2m = z2m_lampy(ust, nazwa)
    if not z2m:
        raise SystemExit('Nie znam lampki „%s”.' % nazwa)
    t, mq = ust['temat'], Mqtt(ust, 'kokpit-sygnal-cli')
    n = Nasluch(ust, [t + '/bridge/response/device/remove'])
    try:
        time.sleep(0.5)
        mq.wyslij(t + '/bridge/request/device/remove', {'id': z2m, 'force': True})
        r = n.czekaj(lambda tm, x: x if isinstance(x, dict) else None, 15)
        print('Usunięta: „%s”. Teraz: sudo kokpit-sygnal dolacz %s' % (z2m, nazwa) if r and r.get('status') == 'ok'
              else 'Nie usunąłem „%s”: %s' % (z2m, (r or {}).get('error', 'brak odpowiedzi')))
    finally:
        n.koniec()


def proba(nazwa):
    ust = wczytaj_ustawienia()
    z2m = z2m_lampy(ust, nazwa)
    if not z2m:
        raise SystemExit('Nie znam lampki „%s”.' % nazwa)
    Mqtt(ust, 'kokpit-sygnal-cli').wyslij(ust['temat'] + '/' + z2m + '/set', {'effect': 'blink'})
    print('Lampka „%s” powinna właśnie mrugnąć (stan się nie zmienia).' % z2m)


def stan():
    print('kokpit-sygnal %s' % WERSJA)
    print('klucz urządzenia: %s' % ('jest' if czytaj_klucz() else 'brak — sparuj: sudo kokpit-sygnal paruj <kod>'))
    try:
        with open(STAN, encoding='utf-8') as f:
            s = json.load(f)
    except (OSError, ValueError):
        print('usługa: brak stanu (sprawdź: systemctl status kokpit-sygnal)')
        return
    print('ostatnio: %s · baza: %s · Zigbee2MQTT: %s' % (s.get('czas'), 'odpowiada' if s.get('baza') else 'nie odpowiada', s.get('zigbee') or 'stan jeszcze nieznany'))
    if s.get('blad'):
        print('kłopot: %s' % s['blad'])
    for id, l in (s.get('lampy') or {}).items():
        cel = l.get('cel') or [None, None]
        pyt, trasa = bool(l.get('pytanie')), bool(l.get('trasa'))
        inne = ' i '.join(x for x, b in (('barwą pytania „gdzie”', pyt), ('zielonym — czeka trasa', trasa)) if b)
        if cel[1]:
            co = 'świecić (teraz na zmianę z %s)' % inne if inne else 'świecić (teraz miga)' if l.get('miga') else 'świecić'
        else:
            co = ('nie świecić (teraz na zmianę barwa pytania „gdzie” i zielony — czeka trasa)' if pyt and trasa
                  else 'nie świecić (teraz barwa pytania „gdzie”)' if pyt else 'nie świecić (teraz zielony — czeka trasa)' if trasa else 'nie świecić')
        print('lampka %s (%s): ma %s · %s · %s' % (id, l.get('z2m'), co,
              'potwierdzone' if l.get('potwierdzona') == cel[0] else 'czeka na potwierdzenie',
              {None: 'żarówka odpowiada' if l.get('dostepna') else 'stan żarówki nieznany', 'nie_ma': 'żarówka niedołączona', 'nie_odpowiada': 'żarówka nie odpowiada'}[l.get('klopot')]))


def main(arg):
    if len(arg) < 2 or arg[1] in ('-h', '--help', 'pomoc'):
        print(__doc__)
        return
    if arg[1] == '--wersja':
        print(WERSJA); return
    if 'XDG_CONFIG_HOME' not in os.environ:
        os.environ['XDG_CONFIG_HOME'] = os.path.join(KATALOG, 'mqtt')      # pliki opcji mosquitto_pub i mosquitto_sub (hasło brokera)
    co, reszta = arg[1], arg[2:]
    if co == 'praca':
        praca()
    elif co == 'paruj' and len(reszta) == 1:
        paruj(reszta[0])
    elif co == 'dolacz' and len(reszta) == 1:
        dolacz(reszta[0])
    elif co == 'usun' and len(reszta) == 1:
        usun(reszta[0])
    elif co == 'proba' and len(reszta) == 1:
        proba(reszta[0])
    elif co == 'stan':
        stan()
    else:
        raise SystemExit('Polecenia: praca · paruj <kod> · dolacz <lampka> · usun <lampka> · proba <lampka> · stan')


if __name__ == '__main__':
    main(sys.argv)
KOKPIT_SYGNAL_KONIEC
chmod 0755 /opt/kokpit/bin/kokpit-sygnal
ln -sf /opt/kokpit/bin/kokpit-sygnal /usr/local/bin/kokpit-sygnal
cat > "$KAT/ustawienia.json" <<KONIEC
{"supabase": "https://srmiealxhcbjornmnboe.supabase.co", "klucz_strony": "sb_publishable_NkiS-_7GBmW5d3ufWjjFEg_CuCpaADz", "mqtt": {"host": "127.0.0.1", "port": 1883}, "temat": "zigbee2mqtt"}
KONIEC
chown root:kokpit-sygnal "$KAT/ustawienia.json"; chmod 0640 "$KAT/ustawienia.json"
cat > /etc/systemd/system/kokpit-sygnal.service <<KONIEC
# Kokpit — sygnał (instalator $WERSJA)
[Unit]
Description=Kokpit — sygnał: lampki Zigbee sterowane z aplikacji ZDZISŁAW
After=network-online.target mosquitto.service zigbee2mqtt.service
Wants=network-online.target

[Service]
Type=simple
User=kokpit-sygnal
Group=kokpit-sygnal
Environment=XDG_CONFIG_HOME=$KAT/mqtt
ExecStart=/opt/kokpit/bin/kokpit-sygnal praca
RuntimeDirectory=kokpit-sygnal
Restart=always
RestartSec=5
NoNewPrivileges=yes
ProtectSystem=strict
ProtectHome=yes
PrivateTmp=yes
ProtectKernelTunables=yes
ProtectControlGroups=yes
RestrictAddressFamilies=AF_INET AF_INET6 AF_UNIX

[Install]
WantedBy=multi-user.target
KONIEC
systemctl daemon-reload
systemctl enable zigbee2mqtt kokpit-sygnal >/dev/null 2>&1
systemctl restart zigbee2mqtt

krok "6/6 Pierwszy start Zigbee2MQTT i parowanie z aplikacją"
printf 'Czekam na Zigbee2MQTT'
OK=0
for i in $(seq 1 120); do
  ST=$(XDG_CONFIG_HOME="$KAT/mqtt" timeout 8 mosquitto_sub -t zigbee2mqtt/bridge/state -C 1 -W 5 2>/dev/null || true)
  case "$ST" in *online*) OK=1; break ;; esac
  printf '.'; sleep 5
done
echo
if [ "$OK" != 1 ]; then
  echo "Zigbee2MQTT nie wystartował w 10 minut. Zobacz: sudo journalctl -u zigbee2mqtt -n 60"
  exit 1
fi
echo "Zigbee2MQTT działa."
systemctl restart kokpit-sygnal
if [ -s "$KAT/klucz" ]; then
  echo "Kokpit jest już sparowany z aplikacją. Nowe parowanie: sudo kokpit-sygnal paruj <kod>"
else
  echo "Połącz Kokpit z aplikacją: u ZDZISŁAWA napisz „sygnał parowanie” i wpisz tu 8 cyfr kodu."
  for p in 1 2 3; do
    read -r -p "Kod: " KOD < /dev/tty || break
    if /opt/kokpit/bin/kokpit-sygnal paruj "$KOD"; then break; fi
  done
fi
echo
echo "Gotowe (kokpit-sygnal $WERSJA)."
echo "  Stan:                         sudo kokpit-sygnal stan"
echo "  Gdy żarówka będzie na miejscu: sudo kokpit-sygnal dolacz dyspozytor"
