---
name: lodz-kulturalny-radar
description: "Użyj przy radarze Łodzi: źródła, pułapki, format raportu."
version: 1.0.0
author: resarch
license: MIT
metadata:
  hermes:
    tags: [lodz, kultura, wydarzenia, cron, research]
    related_skills: [competitor-news-monitor, blogwatcher]
---

# Łódzki radar kulturalny

## When to Use
Użyj przy generowaniu lub dostrajaniu cotygodniowego radaru kulturalnego Łodzi (cron `e4a97f5dc1ca`), albo gdy użytkownik pyta, co się dzieje w Łodzi (wydarzenia, domy kultury, giełdy, meetpy AI).

Cron job „Kulturalny radar Łodzi” (id `e4a97f5dc1ca`, niedziele 20:30 Europe/Warsaw, continuity=true, deliver=inbox, attach_to_session). Zakres: wydarzenia w Łodzi z najbliższych 7 dni. Priorytety zadania: AI/IT, książki/humanistyka, kiermasze i giełdy (winyle, kasety, antyki, pióra), wystawy/muzea/prolongacje, DOMY KULTURY, kultura ogólna.

## Źródła i sprawdzone pułapki dostępu (stan XII 2026)
- `uml.lodz.pl/kalendarz-wydarzen` — SSR, działa curl+UA; najbogatsze źródło (instytucje miejskie, pełny program jarmarku Piotrkowska z godzinami co dzień). Dodatkowo `uml.lodz.pl/swieta-w-lodzi`.
- `dziswlodzi.pl/wydarzenia` — SSR, działa curl; agregator z kategoriami.
- `lcw.lodz.pl/kalendarz-wydarzen` — Łódzkie Centrum Wydarzeń (jarmark, Łódź You Sing, Łódzkie Betlejem); **self-signed SSL** → w Pythonie `ssl._create_unverified_context()` albo web_search.
- `msk.lodz.pl/kalendarz-msk` — Sieć Miejskiej Strefy Kultury (domy kultury: Żubardź/Żubardzka 3, Polesie/Ośrodek Sztuki, Widzew Wschód/DK „502”, Stary Widzew/DK Widok, Dąbrowa, Teofilów/Lutnia, Żabieniec, Karolew); **kalendarz ładowany JS** → użyj web_search po stronach filii (np. `msk.lodz.pl/msk-zubardz/`).
- `ldk.lodz.pl/wydarzenia` — Łódzki Dom Kultury (instytucja województwa; eventy też w Łodzi, np. Klub Wytwórnia); SSL bywa problematyczny jak LCW.
- `ec1lodz.pl/eventy` — EC1 Łódź Miasto Kultury = Centrum Nauki i Techniki + NCKF (Narodowe Centrum Kultury Filmowej; Kino Odeon/NCKF) + CKNI (Centrum Komiksu) + Planetarium; podstrony wydarzeń mają pełne opisy.
- `piklodz.pl/kalendarz-wydarzen` — PIK, głównie bilety (koncerty/teatr/stand-up).
- `kinowo.net/lodz/...` — repertuar kin Łodzi, SSR, tagi formatów (IMAX/4DX/DUB/NAP).
- AI/IT: `meetupai.pl/wydarzenia` (MeetUpAI Łódź, SkyHub, Narutowicza 34), `luma.com` (AI Jam Łódź — cykliczne, ~mies.), web_search „meetup AI Łódź”.
- Kiermasze/giełdy: `m1lodz.pl/wydarzenia` (Wyspa Winyli, Bazar Rozmaitości), `gieldakolekcjonerska.com.pl` (Ogólnopolska Giełda Rzeczy Dawnych @ EXPO — edycje zwykle marzec i listopad), targi Księży Młyn (przedzalniasztuki.pl), CH Tulipan, Pasaż Łódzki.
- Muzea: MS1 (`ms1.pl`), Muzeum Miasta Łodzi, EXPO Łódź (`expo-lodz.pl/kalendarz-wydarzen`), Fabryka Sztuki, CMW, Dom Literatury (`pulsliteratury.pl`).
- Muzyka: Filharmonia (`filharmonia.lodz.pl/repertuar-filharmonii-lodzkiej`), Akademia Muzyczna (`amuz.lodz.pl` — AŻ Festiwal, Żubardzka 2a), Klub Wytwórnia (Łąkowa 29), Atlas Arena, Teatr Nowy/Muzyczny/Mały, Cyrk pod Zielonym Xiężycem.

## Format raportu
Polski, max ~60 linii, pogrupowany wg kategorii (AI/IT → książki → kiermasze → wystawy → domy kultury → inne). Pozycja: DATA/GODZINA — nazwa — miejsce — jednozdaniowy opis — link. Deduplikacja względem poprzedniego raportu (continuity). Koncówka „Na baczności” (nieogłoszone edycje cykli). Read-only — bez zapisów plików. Filtrować miasto Łódź (wydarzenia wojewódzkie tylko jeśli odbywają się w Łodzi).

## Znane cykle (do rozpoznawania przy deduplikacji)
AI Jam Łódź (~mies., luma), MeetUpAI Łódź (~mies., SkyHub), Jarmark „Święta na Piotrkowskiej” (LCW, XI–XII), AŻ Festiwal (AM), Łódź You Sing (scena przy jarmarku), Puls Literatury (Dom Literatury, XII).