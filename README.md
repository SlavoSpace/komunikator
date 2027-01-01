# zdzislaw.dysza.app — aplikacja ZDZISŁAW

Aplikacja załogi Pracowni Sushi w dysza.app — komunikator firmy, wersja na komputer (działa też na tablecie i telefonie).

- **Logowanie** — login z karty i PIN z manager.dysza.app (wspólne okno modułów dysza.app).
- **Rozmowy** — jeden na jeden i w grupach (grupy ustawia Architekt: wszyscy, zespoły albo wybrane osoby).
- **Zdjęcia** — z telefonu albo komputera (także wklejone ze schowka); strona zmniejsza je przed wysłaniem. Pliki leżą
  w prywatnym kuble bazy: zdjęcie widzą tylko osoby z tej rozmowy.
- **Zamówienie z DYSZY** — kod zamówienia (np. Ab12-Cd34) wpisany w wiadomości, w podpisie zdjęcia albo u ZDZISŁAWA
  daje krótką informację o zamówieniu: dzień i godzina, miejsce, kwota, płatność, pozycje. Bez danych klienta.
  Zamówienie przyjęte przed chwilą albo na kolejny dzień ZDZISŁAW sprawdza w DYSZY na żądanie — karta przychodzi
  po kilku sekundach. DYSZA rozróżnia wielkie i małe litery w kodzie.
- **Reakcje** — serce, uśmiech i cztery inne znaki pod wiadomością albo zdjęciem: na komputerze przycisk przy dymku,
  na telefonie przytrzymanie dymka. Jedna reakcja osoby na wiadomość; widać, kto dał który znak.
- **GIF-y** — dodatek z wyłącznikiem (ustawia Architekt): ikona GIF przy polu pisania otwiera wyszukiwarkę GIPHY;
  wybrany GIF idzie jak zdjęcie. Aplikacja zapisuje tylko identyfikator GIF-a — plik przychodzi prosto z GIPHY.
  Bez GIF-ów (wyłączone albo GIPHY nie działa) reszta aplikacji pracuje bez zmian.
- **Odpowiedź na wiadomość** — na komputerze przycisk przy dymku (obok reakcji), na telefonie przytrzymanie dymka
  i „Odpowiedz”. Nad odpowiedzią stoi cytat; stuknięcie w cytat pokazuje wiadomość, na którą odpowiedziano.
- **Ikona grupy** — Architekt wybiera w ustawieniach grupy kolor ikony i emoji (znaki Unicode obecne na każdym systemie).
- **Oznaczanie osób** — w grupie po wpisaniu @ pojawia się lista osób tej grupy i „wszyscy”. Oznaczona osoba dostaje
  powiadomienie na telefon (kto i w jakiej grupie — bez treści wiadomości), a przy rozmowie na liście staje znak @.
- **Przydomki** — każdy może wybrać jedno słowo, pod którym widać go w rozmowach zamiast imienia (karta „Przydomek”
  w ustawieniach). Login, imię i nazwisko zostają; osoby o tym samym imieniu bez przydomka dostają literę nazwiska.
- **Nowa wiadomość daje znać** — każda wiadomość (także w grupie) wysyła na urządzenia odbiorców powiadomienie systemowe:
  kto pisze i w jakiej rozmowie, bez treści. Działa, gdy karta jest w tle albo zamknięta; stuknięcie otwiera tę rozmowę.
  Kto ma rozmowę przed oczami, powiadomienia nie dostaje. Na karcie przeglądarki ikona dostaje czerwoną kropkę z liczbą
  nieprzeczytanych, a tytuł — liczbę w nawiasie.
- **Liczba na ikonie aplikacji** — iPhone i iPad (aplikacja z ekranu początkowego, z włączonymi powiadomieniami) oraz
  aplikacja zainstalowana na komputerze pokazują na swojej ikonie liczbę nieprzeczytanych wiadomości. Liczba zmienia się
  z każdym powiadomieniem i przy otwartej aplikacji; znika, gdy wszystko przeczytane. Gdy jej nie widać na iPhonie albo
  iPadzie: Ustawienia → Powiadomienia → ZDZISŁAW → „Plakietki”.
- **ZDZISŁAW** — osoba z dostępem do kart klientów wpisuje numer telefonu i dostaje kartę klienta z modułu Klient.
  Kartę widzi tylko pytający; nie trafia do rozmów, do powiadomień ani do pamięci przeglądarki. Numer z setki klientów
  z największą liczbą zamówień ma w karcie znaczek „Top 100 · miejsce N”.
- **Zmiana płatności** — dyspozytor pisze u ZDZISŁAWA „Zmiana” i kod zamówienia, wypełnia formularz (Gotówka, Karta,
  BLIK — jeden albo dwa sposoby, razem kwota zamówienia) i wysyła wniosek do grupy wniosków. Osoba, która prowadzi
  Rejestr Fabryki, zatwierdza go albo odrzuca; zatwierdzenie zapisuje płatność we wpisie Rejestru.
- **Ogłoszenia** — kto należy do grupy, pisze u ZDZISŁAWA „Ogłoszenie” i wypełnia formularz: grupa, treść, załącznik
  (zdjęcie albo plik PDF, Word, Excel, PowerPoint, TXT, CSV do 10 MB), czas trwania (dziś, 3, 7 albo 30 dni) i kolor kartki.
  Ogłoszenie staje w grupie jako kartka z małym „OK”. Kto nie stuknie „OK”, nie czyta dalszych wiadomości tej grupy
  i w niej nie pisze. Po czasie trwania ogłoszenie znika. Autor widzi, kto potwierdził, i może ogłoszenie wycofać.
- **Sygnał** — u ZDZISŁAWA „sygnał dyspozytor”: karta z przyciskami ON i OFF zapala i gasi czerwoną lampkę w pokoju
  dyspozytora (żarówka Zigbee, którą steruje Kokpit Fabryki). Po ON lampka świeci światłem ciągłym przez minutę, potem
  aż do OFF miga (2 s zgaszona, 2 s świeci; rytm w bazie). Pytanie „gdzie KOD” w Transporcie zapala lampkę na niebiesko
  na minutę, a eksport DYSZY, który czeka na trasę z Routific, na zielono — aż trasa zostanie wgrana; kilka barw naraz
  świeci na zmianę. Karta pokazuje, kto i kiedy przełączył lampkę, czy Kokpit to potwierdził i co jeszcze świeci.
  Katalog kokpit/ — instalator dodatku Kokpitu: jawny (adres bazy i klucz strony jak w index.html), hasła losuje Kokpit
  przy instalacji.
- **Żarówka nie odpowiada** — przełącznik Architekta w ustawieniach grupy (na start wyłączony). Gdy włączony, a żarówka
  kontrolna w pokoju dyspozytora nie odpowiada przez 2 minuty (Kokpit zgłasza brak żarówki, modułu Zigbee albo odpowiedzi),
  grupa się blokuje: zamiast pola pisania stoi obrazek smutnego ZDZISŁAWA z przepaloną żarówką i napis „żarówka kontrolna
  nie działa = grupa zablokowana”; wiadomości czyta się dalej, „OK” i reakcje działają. Odblokowuje żarówka, która znów
  odpowiada, albo przełącznik OFF. Architekt dostaje powiadomienie o blokadzie.
- **Przycisk „Wstecz”** — w telefonie z Androidem i w przeglądarce zamyka to, co na wierzchu (powiększone zdjęcie, pasek reakcji,
  wybór GIF-a), potem wraca ze szczegółów do rozmowy i z rozmowy do listy; dopiero z listy wychodzi z aplikacji.
- **Aplikacja na Androida** — plik do instalacji i trzy kroki: zdzislaw.dysza.app/android/ (ramka na tę stronę; logowanie i powiadomienia
  jak w przeglądarce Chrome tego telefonu).
- **Nowa wersja** — otwarta aplikacja sama zauważa, że opublikowano nowszą stronę: pod nagłówkiem pojawia się pasek
  „Jest nowa wersja — odśwież”. Stuknięcie wczytuje nową stronę i wraca do otwartej rozmowy; samo nic się nie przeładowuje.
- **Aplikacja na iPhone'a i iPada** — ta sama strona w aplikacji ze sklepu (na razie próbnej, z TestFlight). Powiadomienia
  włącza się w niej tak samo, jednym przyciskiem; przychodzą drogą Apple, a liczbę nieprzeczytanych na ikonie stawia system.
- **Ustawienia** — żółty znak promieniowania w prawym górnym rogu (ten sam, co na plecach ZDZISŁAWA) otwiera okno ustawień:
  powiadomienia na tym urządzeniu, ostatnie próby, moje urządzenia, przydomek, ZDZISŁAW jako ikona i wylogowanie.
  Zamyka je krzyżyk, ten sam znak, Esc albo „Wstecz”.
- **Kącik ZDZISŁAWA** — ZDZISŁAW obraca się powoli i wita po przydomku albo imieniu. Stuknięty mówi na 5 sekund to samo,
  co na planie sali w Tablicy: imieniny, kawał, święto dnia, wzór, Księżyc, „ZDZISŁAW donosi” albo pochwała. Wszystko
  liczy się na urządzeniu — bez sieci. Postać stoi w miejscu i jest zawsze cała; długi tekst dostaje mniejsze pismo.
  Przy ustawieniu systemu „ogranicz ruch” ZDZISŁAW stoi przodem.
- **Ikona na ekranie** — iPhone i iPad: Safari → Udostępnij → „Do ekranu początkowego”; Android i komputer: „Zainstaluj aplikację”.
- **Powiadomienia** — każdy włącza je raz na swoim urządzeniu, w ustawieniach: „Włącz powiadomienia”, potem „Wyślij próbne
  powiadomienie” (urządzenie pokazuje je i odsyła potwierdzenie, a aplikacja pokazuje, po ilu sekundach doszło).
  Na iPhonie i iPadzie powiadomienia działają po otwarciu aplikacji z ikony na ekranie (iOS i iPadOS 16.4 lub nowszy) —
  karty Safari w tle system nie budzi.

Dostęp nadaje kierownik w manager.dysza.app (moduł „ZDZISŁAW”, rola „Załoga”).

Strona nie zawiera żadnych danych. Po zalogowaniu dane przychodzą z funkcji bazy `zdzislaw_*` (karta klienta: `klient_*`),
które same pilnują dostępu.
Powiadomienia wysyła funkcja `zdzislaw-push`: do przeglądarek drogą Web Push (treść szyfrowana dla jednego urządzenia),
do aplikacji na iPhone'a i iPada drogą Apple — w obu tylko „kto pisze i gdzie”, bez treści wiadomości.
O pojedyncze zamówienie, którego baza jeszcze nie zna, pyta DYSZĘ funkcja `zdzislaw-zamowienie`.

Wersja 2027-01-01 19:37 · c02c4e0
