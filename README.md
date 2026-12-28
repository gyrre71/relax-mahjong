# Mahjong – solitaire, Výzva a online rebríček

Godot 4.3+ (renderer Compatibility – beží na PC, Androide aj webe).

## Spustenie
1. Godot → Import → vyber `project.godot` v tomto priečinku.
2. F5. Hlavná scéna je `main.tscn` (menu), hra je `game.tscn`.

## Špeciálny pár a drahokamy
- V každej hre (aj v každom kole výzvy) sú **dva rovnaké kamene so zlatým žiariacim rámom a drahokamom v rohu**.
  Vyberajú sa z posledných 40 % ťahov riešenia, takže sú hlboko pod ostatnými (v testoch zakryté vo všetkých rozdaniach).
- Párujú sa **len navzájom** (nie s obyčajným kameňom rovnakého motívu), preto hra zostáva riešiteľná. Pri zamiešaní sa označenie
  presunie na nový hlboký pár. Po spárovaní sa už nedá ísť späť.
- Odmena: **35 drahokamov + 150 bodov** (výzva: +10 drahokamov za každú úroveň, body × úroveň, majstrovské kolo 2× drahokamy).
- Za každých **100 drahokamov** si hráč vyberie darček: 3× nápoveda, 2× zamiešanie, 2× magnet alebo 2× +30 s.
  Nevybraný darček (napr. pri zatvorení hry) sa ponúkne v menu. Drahokamy sú v hre hore pri ikonke a v menu.
- Nastavenie: `SPECIAL_GEMS`, `SPECIAL_POINTS` v `game.gd`, `GEMS_PER_GIFT` a `GIFTS` v `rewards.gd`.

## Pomocníci a hviezdy
- **Pomocníci** sa zbierajú a zostávajú aj do ďalších hier (`user://inventory.json`). Nový hráč dostane darček: 2 nápovedy, 1 zamiešanie, 1 magnet, 1× +30 s.
  - **Nápoveda zdarma** – bez straty bodov aj času · **Zamiešanie zdarma** – aj vo výzve, keď dôjdu zamiešania
  - **Magnet** – sám odstráni jeden voľný pár
- **Hviezdy za výhru vo voľnej hre:** 1 za dohranie, +1 bez nápovedy/zamiešania/magnetu, +1 za rýchlosť (do 2,5 s na kameň).
  Za každú hviezdu jeden náhodný pomocník (nápoveda 35 %, zamiešanie 30 %, magnet 25 %, +30 s 10 %).
- **Výzva:** za každú dohranú hru jeden pomocník, za majstrovské kolo dvaja.
- Pomocníci sa míňajú automaticky pred platenými verziami (napr. nápoveda najprv použije žetón, až potom stojí body/čas).
- Menu → **Ako sa hrá** vysvetľuje body, hviezdy a pomocníkov. Nastavenia sú v `scripts/rewards.gd` a `STAR_PAR_PER_TILE` v `game.gd`.

## Vzhľad
- **Pozadie plochy** (Menu → Nastavenia → Pozadie): 10 pozadí podľa návrhov autora (Tradičná plsť, Bambusové drevo, Záhrada sakury,
  Jadeit a zlato, Starý pergamen, Nočné lampióny, Modrý porcelán, Rybník s koi, Neónové mesto, Hmlisté hory) a 6 generovaných: Zelené plátno, Nefrit s vlnkami, Drevený stôl, Nočné nebo, Levanduľa,
  Tmavá bridlica – alebo „Podľa sady kameňov“ (predvolené). Obrázky sú v `assets/bg/` (1920×1080, vygenerované).
- **Rozhranie:** písmo Inter, zaoblené tlačidlá s ikonami (`assets/icons/`), zlaté hlavné tlačidlá, údaje hore v kapsulách,
  tlačidlá dole na polopriesvitnom paneli, v menu sa vznášajú kamene. Celý štýl je v `scripts/ui_style.gd`.
- Prepínač „Stmaviť zablokované kamene“ je teraz v Nastaveniach.

## Sady kameňov, efekty a zvuky (Menu → Nastavenia)
- **Sady kameňov:** Klasické, Slonovina, Jadeit (zelený mramor + zlato), Modrý porcelán, Neón (všetky podľa návrhov autora projektu; textúra líca je v `_face.png` v priečinku sady), Veľké symboly (tradičné motívy nakreslené hrubo a veľko, sýte farby, slonovinové líce na zelenom základe – kvôli čitateľnosti aj na malom displeji), Moderné (čísla, bodky, bambusy, vetry so smerovou šípkou V/J/Z/S, draky ako drahokamy),
  Symboly (7 tvarov × 5 farieb – najľahšie čitateľné) a Klasické tmavé. Každá sada má vlastné farby kameňa aj stola.
  Motívy sú v `assets/tiles/<sada>/`, farby v `TileDefs.THEMES` (`scripts/tile_defs.gd`).
- **Efekty pri odstránení:** Iskry (kamene preletia k sebe a prasknú, žiara, svetelný kruh), Konfety, Jednoduché, Bez efektov.
  K tomu letiace body „+15“, nápis „Kombo ×N!“ a konfety cez celú obrazovku pri dohraní kola / výhre. Tlačidlo Ukážka ich predvedie.
- **Zvuky** (výber, pár – s kombom vyšší tón, chyba, zamiešanie, oslava) sa generujú priamo v kóde (`scripts/sfx.gd`), dajú sa vypnúť.
- Nastavenia sa ukladajú do `user://settings.json`.

## Režim Výzva (nekonečná)
- Spustí sa **hneď po otvorení aplikácie** a **nikdy sa nekončí** – hry idú jedna za druhou. Dá sa len prerušiť.
- Pri zatvorení okna, odchode do menu alebo prepnutí aplikácie sa rozohraná hra uloží (`user://challenge_save.json`).
  Pri ďalšom otvorení sa hra opýta: **Pokračovať** v rozohranej hre, alebo **Nová hra** (nová plocha; úroveň a celkové skóre zostávajú,
  body z nedohranej hry sa odpočítajú). Ak bola aplikácia zatvorená medzi dvoma hrami, rovno začne ďalšia hra.
- **Bez časového limitu.** Body: 10 za pár + kombo, × číslo úrovne; za dohranú hru **100 × úroveň** (majstrovské kolo ×3);
  **bonus za rýchlosť** – limit je 2,5 s na kameň, každá ušetrená sekunda = 2 × úroveň bodov.
- V každej hre 2 zamiešania zdarma (+ zo skladu). Keď sa minú, zamiešanie stojí 50 bodov – hra sa nikdy nezasekne.
  Nápoveda bez zásob stojí 20 bodov. Krok späť vo výzve nie je.
- **Každá dohraná hra sa zapíše pod prihlásený účet do online rebríčka** (score = body za hru, boards = úroveň)
  a ukáže sa okno s výsledkom a tabuľkou (top 10 + tvoj riadok). **OK** = ďalšia hra. Za každú hru dostaneš pomocníka (majstrovské kolo 2).
- **Úrovne:** každá úroveň má 7 hier, **7. je majstrovské kolo**: ťažké rozloženie, nefunguje nápoveda, zablokované kamene sa nestmavujú.
  Tvary: úroveň 1 ľahké a stredné, úroveň 2 stredné a náhodné, úroveň 3–4 stredné, ťažké a náhodné, od úrovne 5 ťažké a náhodné.
- **Najviac 72 kameňov na ploche** (`RandomLayout.fit`): väčšie tvary prídu o spodnú vrstvu (vyššie vrstvy klesnú),
  takže sa zmenší aj pôdorys a kamene sú väčšie. Platí pre všetky režimy.
- Menu (tlačidlo s domčekom v hre): Pokračovať vo výzve, **samostatné hry** (Voľná hra, Zásobník – nepočítajú sa do rebríčka),
  Rebríček, Ako sa hrá, Nastavenia, Účet.
- **Rebríček je zoradený podľa súčtu bodov** zo všetkých dohraných hier. Pre existujúcu databázu spusti v Supabase
  `supabase/004_rebricek_sucet.sql` (nový `schema.sql` ho už obsahuje).
- **Ak už máš databázu z `schema.sql`, spusti v Supabase ešte `supabase/002_player_data.sql`.** (Nový `schema.sql` ho už obsahuje.)

### Ako funguje prihlásenie
- Menu → **Prihlásiť sa** → registrácia (e-mail, prezývka, heslo) alebo prihlásenie. Prihlásenie sa pamätá
  (`user://session.json`), token sa obnovuje automaticky.
- Výsledok každej dohranej hry výzvy sa odošle hneď. Keď hráč nie je prihlásený alebo nemá internet, výsledok sa odloží
  (`user://pending_scores.json`) a odošle sa po prihlásení / pri ďalšom spustení.
- Rebríček ukazuje súčet bodov, počet hier a najvyššiu úroveň každého hráča (top 50), tvoj riadok je zvýraznený.
- Ochrana proti podvádzaniu je zatiaľ základná (databáza kontroluje rozsah hodnôt a vlastníka záznamu).

## Čo je hotové
- Klasický Mahjong solitaire (Shanghai): voľný kameň = nič naň neleží a má voľnú ľavú alebo pravú stranu.
- 16 rozložení v `layouts/*.json`: Korytnačka (144), Pyramída (120), Pevnosť (140), Drak (78), Motýľ (126), Srdce (134),
  Hviezda (96), Kríž (92), Kriváň (114), Hrad (126), Diamant (116), Mačka (124), Schody (144), Tehly (140, pol posun), Okno (144), Mini (36).
- **Náhodný tvar** (posledná položka v menu): zakaždým nové symetrické rozloženie 60–144 kameňov (`scripts/random_layout.gd`).
- **Ukladanie rozohranej hry**: automaticky po každom ťahu, každých 5 s a pri zatvorení / prepnutí appky (Android).
  Po spustení hra pokračuje tam, kde si skončil – aj na náhodnom tvare. Súbor `user://savegame.json`.
- **Rekordy** pre každé rozloženie (najlepší čas, skóre, počet výhier) v `user://stats.json`, zobrazia sa po výhre.
- Každé rozdanie je riešiteľné (generuje sa spätným odohraním hry).
- Nápoveda (−20 b.), Späť, Zamiešať (−30 b., zamieša len zostávajúce kamene opäť riešiteľne).
- Detekcia „žiadny ťah“, okno výhry, časovač, skóre s kombom (páry do 3 s za sebou), bonus za čas.
- Prepínač „Stmaviť zablokované“.
- Kvety sa párujú s ľubovoľným kvetom, ročné obdobia s ľubovoľným obdobím.

## Štruktúra
| Súbor | Úloha |
| --- | --- |
| `scripts/app.gd` | úvodné menu, prihlásenie/registrácia, rebríček |
| `scripts/game.gd` | hra (voľná + Výzva), klikanie, HUD, dialógy, ukladanie |
| `scripts/cloud.gd` | autoload `Cloud` – Supabase prihlásenie, skóre, rebríček, offline fronta, synchronizácia |
| `scripts/local_data.gd` | údaje v zariadení: export, zlúčenie, import pre synchronizáciu |
| `scripts/cloud_config.gd` | **sem patrí URL a anon kľúč Supabase** |
| `supabase/schema.sql` | databázová schéma pre Supabase (celá) |
| `supabase/002_player_data.sql` | doplnok pre synchronizáciu (ak už máš starú schému) |
| `scripts/rules_solitaire.gd` | pravidlá voľného kameňa, dostupné páry, riešiteľné rozdanie |
| `scripts/tile.gd` | kreslenie kameňa (bok + líce + motív), stavy |
| `scripts/tile_defs.gd` | sada 144 kameňov, kľúč zhody, sady kameňov (témy), textúry |
| `scripts/settings.gd` | nastavenia hráča |
| `scripts/rewards.gd` | pomocníci, drahokamy, darčeky |
| `scripts/gift_picker.gd` | okno s výberom darčeka |
| `scripts/ui_style.gd` | vzhľad rozhrania, ikony, pozadia |
| `scripts/fx.gd` | efekty (iskry, konfety, kruh, letiace body, oslava) |
| `scripts/sfx.gd` | generované zvuky |
| `scripts/random_layout.gd` | generátor náhodných tvarov |
| `layouts/*.json` | pozície `[x, y, z]` v jednotkách kameňa (0.5 = pol kameňa) |
| `assets/tiles/` | 42 motívov 300×400 PNG (klasické) + podpriečinky `modern`, `symbols`, `dark` |
| `tests/test_deal.gd` | test riešiteľnosti: `godot --headless --script res://tests/test_deal.gd` |
| `tests/cloud_test.gd`, `tests/sync_test.gd`, `tests/mock_supabase.py` | test cloud klienta a synchronizácie dvoch zariadení proti falošnému serveru |
| `tests/challenge_driver.gd` | test nekonečnej výzvy (otázka pri otvorení, zápis každej hry, tabuľka): `godot --path . -- --ui-test` |
| `tests/tray_driver.gd` | test režimu Zásobník: `godot --path . -- --driver=res://tests/tray_driver.gd` |
| `tests/rewards_driver.gd` | test pomocníkov a hviezd: `godot --path . -- --driver=res://tests/rewards_driver.gd` |
| `tests/style_driver.gd` | snímky vzhľadu: `godot --path . -- --driver=res://tests/style_driver.gd` |
| `tests/special_driver.gd` | test špeciálneho páru a darčeka: `godot --path . -- --driver=res://tests/special_driver.gd` |
| `tests/fx_driver.gd` | snímky sád a efektov: `godot --path . -- --driver=res://tests/fx_driver.gd` |

## Nové rozloženie
Pridaj JSON do `layouts/` (párny počet kameňov; nad 72 sa tvar automaticky zmenší) a cestu do `LAYOUTS` v `game.gd`.

## Ďalšie kroky
Režim Connect (Shisen-Sho), zvuky, týždenný rebríček, export na Android.
