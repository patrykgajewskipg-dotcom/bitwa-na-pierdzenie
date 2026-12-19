# Bitwa na Pierdzenie

Komediowa bijatyka 3D dla 1–2 graczy na padach Xbox. Zawodnicy ładują bąki spustem RT i odrzucają przeciwnika falą gazu. Przytrzymasz za długo – wybuchniesz sam.

## Areny

- **Restauracja „Pod Złotym Bąkiem”** – stoliki, krzesła, zastawa, bar z butelkami.
- **Szalet Miejski nr 2** – kabiny z wahadłowymi drzwiami, pisuary, piramida papieru toaletowego, migająca świetlówka.
- **Supermarket „Super Sam”** – regały z fasolą i grochem, piramida puszek, wózki, arbuzy.

Arenę wybierasz na ekranie wyboru postaci (góra / dół na padzie gracza 1).

## Jak zagrać na Xbox Series S

1. Otwórz Microsoft Edge na konsoli.
2. Wejdź na adres strony GitHub Pages tego repozytorium (`https://<użytkownik>.github.io/bitwa-na-pierdzenie/`).
3. Poczekaj na załadowanie (ok. 95 MB przy pierwszym uruchomieniu).

## Sterowanie

| Przycisk | Akcja |
|---|---|
| Lewy analog | ruch |
| Prawy analog | obrót kamery |
| RT (przytrzymaj / puść) | ładowanie i wypuszczenie bąka |
| A | skok |
| B | unik |
| X | zdolność specjalna |
| Y | prowokacja (potem szybsze ładowanie) |
| Menu | pauza |

Puść RT tuż po zapełnieniu paska (złota strefa) = **PERFEKCYJNY** bąk. Za długo = eksplozja.
Bez drugiego pada gracza 2 prowadzi komputer.

## Zawartość repozytorium

- `docs/` – gotowa gra (eksport Web z Godota), serwowana przez GitHub Pages.
- `scripts/`, `scenes/`, `project.godot` – projekt Godot 4.7 (renderer Compatibility, fizyka Jolt).
- `models/`, `textures/`, `audio/`, `fonts/` – zasoby gry.
- `tools/` – skrypty Python generujące tekstury PBR, efekty dźwiękowe i muzykę.

## Zasoby zewnętrzne

- Postacie: modele Mixamo z przykładów three.js (Soldier, Michelle).
- Animacje: chód/bieg/stanie z przykładów three.js oraz KayKit Adventurers (Kay Lousberg, CC0) – skoki, trafienia, wstawanie, unik, cieszenie się – przenoszone na szkielet Mixamo w `scripts/retarget.gd`.
- Meble i rośliny: Khronos glTF Sample Assets.
- Tekstury drewna: przykłady three.js.
- Czcionki: Luckiest Guy, Nunito (SIL Open Font License, przez Fontsource).
