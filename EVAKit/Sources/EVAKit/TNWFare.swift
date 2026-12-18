import Foundation

/// Schätzt den TNW-Einzelbillettpreis einer Verbindung aus der Zahl befahrener Zonen.
/// Zonen je Haltestelle (Ort, Name → Zone) stammen aus der TNW-Tickets-App; Preise: tnw.ch, gültig ab 13.12.2026.
public enum TNWFare {
    public struct Estimate: Hashable, Sendable {
        public var zones: Int
        public var isShortRoute: Bool
        public var adult: Double
        public var reduced: Double
        public var validity: String
        /// Route berührt Zonen ausserhalb der Schweiz (≥ 100): GA/Halbtax gelten dort nicht.
        public var abroad: Bool
    }

    /// Stand der hinterlegten Preise (siehe Kommentar oben); bei Tarifänderung mit anpassen.
    public static let tariffDate = "13.12.2026"

    public struct Personal: Equatable, Sendable {
        public var price: Double
        public var notes: [String]
    }

    /// Persönlicher Preis: GA/U-Abo → 0 (nur in der Schweiz; Kind/Hund kommen dazu), Kind (6–16) und Halbtax → reduziert, Jugendliche zahlen Erwachsenentarif.
    public static func personal(_ e: Estimate, _ p: FareProfile) -> Personal {
        var notes: [String] = []
        let reduced = p.age == .child || p.hasHalbtax
        var price = reduced ? e.reduced : e.adult
        if p.hasGA || p.hasUAbo {
            if e.abroad {
                notes.append(p.hasUAbo && !p.hasGA ? "U-Abo gilt in Deutschland nur in den RVL-Zonen 1–3" : "GA gilt in Deutschland nicht")
            } else { price = 0; notes.append("mit \(p.hasUAbo ? "U-Abo" : "GA") gültig") }
        }
        if p.age == .child { notes.append("Kinder bis 6 Jahre fahren gratis") }
        func chf(_ v: Double) -> String { String(format: "%.2f", v) }
        // Kind 6–16 zahlt reduziert, ausser mit Junior-/Kinder-Mitfahrkarte (CHF 30).
        if p.withChild && p.age != .child {
            if p.hasJuniorCard { notes.append("Kind (6–16) gratis mit Junior-/Kinder-Mitfahrkarte") }
            else { price += e.reduced; notes.append("inkl. Kind (6–16) CHF \(chf(e.reduced)) · gratis mit Junior-/Kinder-Mitfahrkarte (CHF 30)") }
        }
        if p.withDog {
            price += e.reduced
            notes.append("inkl. Hund CHF \(chf(e.reduced)) · bis 30 cm Schulterhöhe im Behälter gratis")
        }
        return Personal(price: price, notes: notes)
    }

    // Stufe 0 = Kurzstrecke, 1…8 = Zonen: (Erwachsene, Reduziert, Gültigkeit).
    static let prices: [(Double, Double, String)] = [
        (2.80, 2.10, "½ Std."), (4.50, 3.10, "1 Std."), (5.40, 3.60, "1½ Std."), (7.00, 4.50, "2 Std."),
        (10.00, 5.00, "2 Std."), (11.40, 5.70, "2 Std."), (13.20, 6.60, "2 Std."), (15.20, 7.60, "2 Std."),
        (16.80, 8.40, "3 Std."),
    ]

    /// nil, wenn eine Ein-/Ausstiegshaltestelle keine TNW-Zone hat (z. B. Deutschland, Fernverkehr ausserhalb TNW).
    public static func estimate(_ trip: Trip) -> Estimate? {
        let legs = trip.transitLegs
        guard !legs.isEmpty else { return nil }
        var zones = Set<String>()
        for leg in legs {
            for p in leg.points { guard let z = zone(p.name) else { return nil }; zones.insert(z) }
            for p in leg.intermediateStops { if let z = zone(p.name) { zones.insert(z) } }
        }
        // ponytail: Zonen gezählt, nicht per Nachbarschaft geprüft; Kurzstrecke = 1 Fahrt bis zum 4. Halt.
        let n = min(zones.count, 8)
        let short = legs.count == 1 && legs[0].intermediateStops.count <= 3 && n > 1
        let tier = short ? 0 : n
        let p = prices[tier]
        let abroad = zones.contains { (Int($0) ?? 0) >= 100 }
        return Estimate(zones: n, isShortRoute: short, adult: p.0, reduced: p.1, validity: p.2, abroad: abroad)
    }

    /// EFA liefert eigene Stop-IDs (nicht DIDOK), daher Abgleich über «Ort, Name», «Ort Name» bzw. bei Basel nur «Name».
    static func zone(_ name: String) -> String? { zoneByName[norm(name)] }

    static func norm(_ s: String) -> String {
        s.lowercased().replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
    }

    static let zoneByName: [String: String] = {
        var m = [String: String](minimumCapacity: 4000)
        for line in zoneData.split(separator: "\n") {
            let f = line.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
            guard f.count == 3 else { continue }
            m[norm("\(f[1]), \(f[2])")] = f[0]
            m[norm("\(f[1]) \(f[2])")] = f[0]                       // EFA: «Basel Bachgraben»
            if f[1] == f[2] || f[1] == "Basel" { m[norm(f[2])] = f[0] } // EFA: «Claraplatz», «Basel SBB»
        }
        return m
    }()

    /// Zone|Ort|Name, aus stations.json der TNW-Tickets-App 7.0.2.
    static let zoneData = #"""
100|Binzen (Kr Lörrach)|Dreispitz
100|Binzen (Kr Lörrach)|J.-P.-Hebelstrasse
100|Binzen (Kr Lörrach)|Rathausplatz
100|Brombach (b Lörrach)|Bühl
100|Brombach (b Lörrach)|Friedhof
100|Brombach (b Lörrach)|Großmannstraße
100|Brombach (b Lörrach)|Gustav-Winkler-Siedl.
100|Brombach (b Lörrach)|Hüsinger Straße
100|Brombach (b Lörrach)|Römerstraße
100|Brombach (b Lörrach)|Schöpflin
100|Brombach (b Lörrach)|Schöpflin-Siedlung
100|Brombach (b Lörrach)|Schützenhaus
100|Brombach (b Lörrach)|Zentrum
100|Haagen (Baden)|Haagen/Messe (Lörrach) Bahnhof
100|Haagen (Baden)|Ritterstraße
100|Haagen (Baden)|Röttelnweiler
100|Haagen (Baden)|Sportplatz
100|Haagen (Baden)|Zentrum
100|Hauingen|Hägelberstraße
100|Hauingen|Im Leh
100|Hauingen|Ost
100|Hauingen|Steinenstraße
100|Hauingen|Turnhalle
100|Hauingen|Wiesenbrücke
100|Inzlingen|Abzweigung Au
100|Inzlingen|Bruggewoog
100|Inzlingen|Inzlinger Zoll (CH)
100|Inzlingen|Riehener Straße
100|Inzlingen|Schloßstraße
100|Inzlingen|Wasserschloß
100|Inzlingen|Zoll
100|Lörrach|Alter Markt
100|Lörrach|Arend-Braye-Straße
100|Lörrach|Arndtstraße
100|Lörrach|Baumgartnerstraße
100|Lörrach|Bergstraße
100|Lörrach|Burghof
100|Lörrach|Dinkelbergstraße
100|Lörrach|Dorfstraße
100|Lörrach|Engelplatz
100|Lörrach|Fridolin-Engel-Str.
100|Lörrach|Friedhof
100|Lörrach|Gasthaus Blume
100|Lörrach|Gewerbeschule
100|Lörrach|Goethestraße
100|Lörrach|Grabenstraße
100|Lörrach|Haltinger-Pfad
100|Lörrach|Hauptbahnhof
100|Lörrach|Hauptstraße
100|Lörrach|Heithemstraße
100|Lörrach|Homburg Siedlung
100|Lörrach|Hornbrunnenweg
100|Lörrach|Hünerberg/DHBW
100|Lörrach|Jugendherberge
100|Lörrach|Karl-Herbster-Platz
100|Lörrach|Kindergarten
100|Lörrach|Krankenhaus
100|Lörrach|Lucke
100|Lörrach|Lö-Stetten Freie Waldorfschule
100|Lörrach|Lö-Stetten Konrad-Adenauer-Hof
100|Lörrach|Lörrach Busbahnhof
100|Lörrach|Maienbühl
100|Lörrach|Museum
100|Lörrach|Museum/Burghof
100|Lörrach|Niederfeldplatz
100|Lörrach|Obertüllingen
100|Lörrach|Obertüllingen Parkplatz
100|Lörrach|Parkschwimmbad
100|Lörrach|Rebmannsweg
100|Lörrach|Robert Bosch Straße
100|Lörrach|Röttelnblick
100|Lörrach|Salzertstraße
100|Lörrach|Schillerstraße
100|Lörrach|Schulzentrum
100|Lörrach|Schwarzwaldstraße
100|Lörrach|Senigallia Platz
100|Lörrach|Senser Platz
100|Lörrach|Siedlungsstraße
100|Lörrach|St Friedrich-Ebert-Str
100|Lörrach|St.-Elisbethen-Kranken
100|Lörrach|Steinenweg
100|Lörrach|Stetten Struve Platz
100|Lörrach|Teichstraße
100|Lörrach|Ufhabiweg
100|Lörrach|Untereckstraße
100|Lörrach|Vorengele
100|Lörrach|Wallbrunnstraße
100|Lörrach|Weinbrennerstraße
100|Lörrach|Wintersbuckstraße
100|Lörrach|Zum Blauenblick
100|Rötteln|Rötteln
100|Rümmingen|Altes Rathaus
100|Rümmingen|Lörracher Straße
100|Rümmingen|Schallbacher Straße
100|Rümmingen|Sonne
100|Schallbach (Baden)|Dorfstraße
100|Stetten (Lörrach)|Lörrach-Stetten Bahnhof
100|Stetten (Lörrach)|Lörrach-Stetten Dammstraße
100|Stetten (Lörrach)|Lörrach-Stetten Grenze
100|Stetten (Lörrach)|Lörrach-Stetten Neumatt
100|Stetten (Lörrach)|Tüllingen Steghalden
100|Tumringen|Mühlestraße
100|Tumringen|Oberb.Bettfedernfab.
100|Tumringen|Schule
100|Waidhof|Waidhof
100|Wittlingen (Baden)|Hirschen
10|Allschwil|Bettenacker
10|Allschwil|Binningerstrasse
10|Allschwil|Dorf
10|Allschwil|Engehollenweg
10|Allschwil|Friedhof
10|Allschwil|Gartenhof
10|Allschwil|Gartenstrasse
10|Allschwil|Grabenring
10|Allschwil|Hagmattstrasse
10|Allschwil|Im Brühl
10|Allschwil|Kirche
10|Allschwil|Kreuzstrasse
10|Allschwil|Letten
10|Allschwil|Lindenplatz
10|Allschwil|Merkurstrasse
10|Allschwil|Paradies
10|Allschwil|Parkallee
10|Allschwil|Reservoir
10|Allschwil|Rosenberg
10|Allschwil|Spitzwald
10|Allschwil|Wänglismatten
10|Allschwil|Ziegelei
10|Allschwil|Ziegelhof
10|Allschwil|Zum Sporn
10|Basel SBB|Basel SBB
10|Basel St. Johann|Basel St. Johann
10|Basel|Aeschenplatz
10|Basel|Airolostrasse
10|Basel|Allmendstrasse
10|Basel|Allschwilerplatz
10|Basel|Bachgraben
10|Basel|Badischer Bahnhof
10|Basel|Bahnhof St. Johann
10|Basel|Bankverein
10|Basel|Barfüsserplatz
10|Basel|Bedrettostrasse
10|Basel|Belforterstrasse
10|Basel|Bernerring
10|Basel|Bernoullianum
10|Basel|Bethesda-Spital
10|Basel|Bhfeingang Gundeldingen
10|Basel|Birmannsgasse
10|Basel|Blotzheimerstrasse
10|Basel|Bläsiring
10|Basel|Brausebad
10|Basel|Breite
10|Basel|Brombacherstrasse
10|Basel|Bruderholz
10|Basel|Bruderholzstrasse
10|Basel|Bundesplatz
10|Basel|Burgfelderhof
10|Basel|Burgfelderplatz
10|Basel|Buschweilerweg
10|Basel|Ciba
10|Basel|Claraplatz
10|Basel|Clarastrasse
10|Basel|Denkmal
10|Basel|Drei Linden
10|Basel|Dreirosenbrücke
10|Basel|Dreispitz
10|Basel|Eglisee
10|Basel|Emanuel-Büchel-Strasse
10|Basel|Ensisheimerstrasse
10|Basel|Erasmusplatz
10|Basel|Erlenmatt
10|Basel|Falkensteinerstrasse
10|Basel|Feldbergstrasse
10|Basel|Felix Platter-Spital
10|Basel|Forellenweg
10|Basel|Friedrich-Miescher-Str.
10|Basel|Frobenstrasse
10|Basel|Gellertstrasse
10|Basel|Gempenfluh
10|Basel|General Guisan-Strasse
10|Basel|Gewerbeschule
10|Basel|Grellingerstrasse
10|Basel|Grosspeteranlage
10|Basel|Grosspeterstrasse
10|Basel|Hammerstrasse
10|Basel|Hardstrasse
10|Basel|Hauensteinstrasse
10|Basel|Hechtliacker
10|Basel|Hegenheimerstrasse
10|Basel|Heiliggeistkirche
10|Basel|Heuwaage
10|Basel|Hirzbodenweg
10|Basel|Hirzbrunnen/Claraspital
10|Basel|Hochbergerstrasse
10|Basel|Hoffmann-La Roche
10|Basel|Holbeinstrasse
10|Basel|Holee
10|Basel|Hüningerstrasse
10|Basel|IWB
10|Basel|Im Heimatland
10|Basel|Im Wasenboden
10|Basel|Im langen Loh
10|Basel|Inselstrasse
10|Basel|J. Burckhardt-Strasse
10|Basel|Jakobsberg
10|Basel|Jakobsbergerholzweg
10|Basel|Johanniterbrücke
10|Basel|Kannenfeldplatz
10|Basel|Karl Barth-Platz
10|Basel|Kaserne
10|Basel|Kinderspital
10|Basel|Kirschgarten
10|Basel|Kleinhüningen
10|Basel|Kleinhüningeranlage
10|Basel|Kunsteisbahn
10|Basel|Kunstmuseum
10|Basel|Käferholzstrasse
10|Basel|Lange Erlen
10|Basel|Laupenring
10|Basel|Leimgrubenweg
10|Basel|Lerchenstrasse
10|Basel|MParc
10|Basel|Margarethen
10|Basel|Markthalle
10|Basel|Marktplatz
10|Basel|Mattenstrasse
10|Basel|Messeplatz
10|Basel|Metzerstrasse
10|Basel|Morgartenring
10|Basel|Musical Theater
10|Basel|Musik-Akademie
10|Basel|Mönchsbergerstrasse
10|Basel|Mülhauserstrasse
10|Basel|Münchensteinerstrasse
10|Basel|Nasenweg
10|Basel|Neubad
10|Basel|Neuweilerstrasse
10|Basel|Novartis Campus
10|Basel|Otterbach Grenze
10|Basel|Peter Rot-Strasse
10|Basel|Peter-Merian
10|Basel|Pilgerstrasse
10|Basel|Rankstrasse
10|Basel|Redingstrasse
10|Basel|Rheingasse
10|Basel|Riehenring
10|Basel|Rigistrasse
10|Basel|Rosengartenweg
10|Basel|Rütimeyerplatz
10|Basel|Schifflände
10|Basel|Schorenweg
10|Basel|Schützenhaus
10|Basel|Schützenmattstrasse
10|Basel|Sevogelplatz
10|Basel|Signalstrasse
10|Basel|Solothurnerstrasse
10|Basel|Spalentor
10|Basel|Spitzacker
10|Basel|Sportzentrum Rankhof
10|Basel|St-Louis Grenze
10|Basel|St. Alban-Tor
10|Basel|St. Galler-Ring
10|Basel|St. Jakob
10|Basel|St. Johanns-Tor
10|Basel|Steinenschanze
10|Basel|Strassburgerallee
10|Basel|Studio Basel
10|Basel|Stücki
10|Basel|Surinam
10|Basel|Synagoge
10|Basel|Tellplatz
10|Basel|Theater
10|Basel|Thiersteinerschule
10|Basel|Thomaskirche
10|Basel|Tinguely Museum
10|Basel|Ulmenweg
10|Basel|Universität
10|Basel|Universitätsspital
10|Basel|Voltaplatz
10|Basel|Waldenburgerstrasse
10|Basel|Waldighoferstrasse
10|Basel|Wanderstrasse
10|Basel|Weil am Rhein Grenze
10|Basel|Wettsteinallee
10|Basel|Wettsteinplatz
10|Basel|Wielandplatz
10|Basel|Wiesenplatz
10|Basel|Winkelriedplatz
10|Basel|Wolfschlucht
10|Basel|Zeughaus
10|Basel|Zoo
10|Basel|Zoo Bachletten
10|Basel|Zoo Dorenbach
10|Basel|Zwinglihaus
10|Bettingen|Altes Zollhaus
10|Bettingen|Bückenweg
10|Bettingen|Chrischonaklinik
10|Bettingen|Diakonissenhaus
10|Bettingen|Dorf
10|Bettingen|Mennweg
10|Bettingen|St. Chrischona
10|Binningen|Allschwilerweg
10|Binningen|Bottmingermühle
10|Binningen|Dorenbach
10|Binningen|Drisselweg
10|Binningen|Hohle Gasse
10|Binningen|Hügliacker
10|Binningen|Kronenplatz
10|Binningen|Meiriacker
10|Binningen|Neubadrain
10|Binningen|Oberdorf
10|Binningen|Schloss
10|Binningen|Schwimmhalle
10|Binningen|Spiegelfeld
10|Binningen|Tiefengraben
10|Binningen|Zeigerweg
10|Birsfelden|Bären
10|Birsfelden|Friedhof
10|Birsfelden|Hard
10|Birsfelden|Kirchmatt
10|Birsfelden|Salinenstrasse
10|Birsfelden|Schulstrasse
10|Birsfelden|Stausee
10|Birsfelden|Sternenfeld
10|Bottmingen|Batteriestrasse
10|Bottmingen|Blauenstrasse
10|Bottmingen|Bodenackerstrasse
10|Bottmingen|Drosselstrasse
10|Bottmingen|Fiechthag
10|Bottmingen|Schloss
10|Bottmingen|Sichelweg
10|Bottmingen|Stallenstrasse
10|Bottmingen|Talholzstrasse
10|Bruderholz|Kantonsspital
10|Muttenz|Auhafen
10|Muttenz|Bahnhof
10|Muttenz|Bizenen
10|Muttenz|Dorf
10|Muttenz|Fachhochschule
10|Muttenz|Freidorf
10|Muttenz|Hallenbad
10|Muttenz|Industriepark
10|Muttenz|Kirschgartenstrasse
10|Muttenz|Kriegacker
10|Muttenz|Käppeli
10|Muttenz|Lutzert
10|Muttenz|Mittenza
10|Muttenz|Pantheon
10|Muttenz|Rothausstrasse
10|Muttenz|Rothus
10|Muttenz|Schweizerhalle
10|Muttenz|Schützenstrasse
10|Muttenz|Untere Hard
10|Muttenz|Unterwart
10|Muttenz|Waldhaus
10|Muttenz|Zum Park
10|Münchenstein|APH Hofmatt
10|Münchenstein|Bahnhof
10|Münchenstein|Birseckstrasse
10|Münchenstein|Dorf
10|Münchenstein|Elektra Birseck
10|Münchenstein|Florastrasse
10|Münchenstein|Freilager
10|Münchenstein|Friedhof
10|Münchenstein|Gartenstadt
10|Münchenstein|Grabenacker
10|Münchenstein|Heiligholz
10|Münchenstein|Hofmatt
10|Münchenstein|Klinik Birshof
10|Münchenstein|Limmeren
10|Münchenstein|Loogstrasse
10|Münchenstein|Motorfahrzeug-Prü
10|Münchenstein|Neuewelt
10|Münchenstein|Pumpwerkstrasse
10|Münchenstein|Schaulager
10|Münchenstein|Schlossmatt
10|Münchenstein|Spengler
10|Münchenstein|Sportplatz Au
10|Münchenstein|Zelgweg
10|Münchenstein|Zollweiden
10|Riehen Niederholz|Bahnhof
10|Riehen|Albert Oeri-Strasse
10|Riehen|Am Hang
10|Riehen|Auf dem Rücken
10|Riehen|Bahnhof
10|Riehen|Bahnübergang
10|Riehen|Bettingerstrasse
10|Riehen|Bluttrainweg
10|Riehen|Burgstrasse
10|Riehen|Chrischonaweg
10|Riehen|Dinkelbergstrasse
10|Riehen|Dorf
10|Riehen|Fondation Beyeler
10|Riehen|Friedhof am Hörnli
10|Riehen|Gotenstrasse
10|Riehen|Grenze
10|Riehen|Gänshaldenweg
10|Riehen|Habermatten
10|Riehen|Haidweg
10|Riehen|Hinter Gärten
10|Riehen|Hinterengeli
10|Riehen|Hohlweg
10|Riehen|Hungerbachhalde
10|Riehen|Hörnli Grenze
10|Riehen|In der Au
10|Riehen|Inzlinger Zoll
10|Riehen|Lachenweg
10|Riehen|Lörracherstrasse
10|Riehen|Martinsrain
10|Riehen|Mohrhaldenstrasse
10|Riehen|Moosrain
10|Riehen|Morystrasse
10|Riehen|Mühlestieg
10|Riehen|Niederholzboden
10|Riehen|Otto Wenk-Platz
10|Riehen|Pfaffenloh
10|Riehen|Rotengraben
10|Riehen|Rudolf Wackernagel-St
10|Riehen|Schmiedgasse
10|Riehen|Steingrubenweg
10|Riehen|Talmattstrasse
10|Riehen|Tiefweg
10|Riehen|Wasserstelzen
10|Riehen|Webergässchen
10|Riehen|Weilstrasse
10|Riehen|Wenkenhof
10|Schönenbuch|Dorf
10|Schönenbuch|Im Pfeiffensack
10|Schönenbuch|Niederfeld
11|Aesch BL|Alterszentrum
11|Aesch BL|Arlesheimerstrasse
11|Aesch BL|Bahnhof
11|Aesch BL|Dorf
11|Aesch BL|Gewerbestrasse
11|Aesch BL|Herrenweg
11|Aesch BL|Höhenweg
11|Aesch BL|Neumatt
11|Aesch BL|Schwimmbad
11|Aesch BL|Schürhof
11|Aesch BL|Schützenmattschule
11|Aesch BL|Sonnenweg
11|Aesch BL|Sportanl Löhrenacker
11|Arlesheim|Aliothstrasse
11|Arlesheim|Altenmatteweg
11|Arlesheim|Baselstrasse
11|Arlesheim|Birsweg
11|Arlesheim|Dom
11|Arlesheim|Dorf
11|Arlesheim|Im Lee
11|Arlesheim|Obesunne
11|Arlesheim|Schorenweg
11|Arlesheim|Stollenrain
11|Arlesheim|Walzwerk
11|Biel-Benken BL|Breite
11|Biel-Benken BL|Bruggmatt
11|Biel-Benken BL|Brücke
11|Biel-Benken BL|Dorf
11|Biel-Benken BL|Im Wyler
11|Biel-Benken BL|Kirchgasse
11|Biel-Benken BL|Stöckmatten
11|Biel-Benken BL|Unterdorf
11|Dornach|Apfelsee
11|Dornach|Bahnhof
11|Dornach|Goetheanum
11|Dornach|Gwändweg
11|Dornach|Hügelweg
11|Dornach|Jugendmusikschule
11|Dornach|Kirche
11|Dornach|Metallwerke
11|Dornach|Museumsplatz
11|Dornach|Ober-Erli
11|Dornach|Quidum
11|Dornach|Schiessstand
11|Dornach|Schlatt
11|Dornach|Spital
11|Dornach|Unter-Erli
11|Ettingen|Chirsgärten
11|Ettingen|Dorf
11|Ettingen|Holle
11|Ettingen|Lebernweg
11|Ettingen|Oberdorf
11|Oberwil BL|Auf der Wacht
11|Oberwil BL|Baumgartenweg
11|Oberwil BL|Bertschenacker
11|Oberwil BL|Bleimatt
11|Oberwil BL|Bottmingerstrasse
11|Oberwil BL|Bündtenweg
11|Oberwil BL|Drei Linden
11|Oberwil BL|Goldbrunnen
11|Oberwil BL|Gymnasium
11|Oberwil BL|Hallenrain
11|Oberwil BL|Hochletten
11|Oberwil BL|Hohestrasse
11|Oberwil BL|Hüslimatt
11|Oberwil BL|Im Buech
11|Oberwil BL|Langegasse
11|Oberwil BL|Lätten
11|Oberwil BL|Mühlematt
11|Oberwil BL|Rohrhagstrasse
11|Oberwil BL|Rüti
11|Oberwil BL|Schwanen
11|Oberwil BL|Stallen
11|Oberwil BL|Vorderberg
11|Oberwil BL|Zentrum
11|Pfeffingen|Bellevue
11|Pfeffingen|Bergmattenweg
11|Pfeffingen|Dorf
11|Reinach BL|Aumatten
11|Reinach BL|Bodmenstrasse
11|Reinach BL|Bruggstrasse
11|Reinach BL|Chäppeli
11|Reinach BL|Dorf
11|Reinach BL|Landererstrasse
11|Reinach BL|Landhof
11|Reinach BL|Lochacker
11|Reinach BL|Neu-Reinach
11|Reinach BL|Neuhofstrasse
11|Reinach BL|Reinacherhof
11|Reinach BL|Surbaum
11|Reinach BL|Süd
11|Reinach BL|TechCenter Kägen
11|Reinach BL|Vogesenstrasse
11|Therwil|Birsmatt
11|Therwil|Jurastrasse
11|Therwil|Känelmatt
11|Therwil|Lindenfeld
11|Therwil|Löwenkreisel
11|Therwil|Mittlerer Kreis
11|Therwil|Mooswasen
11|Therwil|Zentrum
12|Bättwil|Dorf
12|Flüh|Mühle
12|Flüh|Schulhaus
12|Flüh|Station
12|Flüh|Sternenbergstrasse
12|Hofstetten SO|Bergmattenweg
12|Hofstetten SO|Ettingerstrasse
12|Hofstetten SO|Mariasteinstr.
12|Hofstetten SO|Milchhüsli
12|Hofstetten SO|Unterdorf
12|Hofstetten SO|Witterswilerstr.
12|Leymen|Mairie (F)
12|Leymen|Station (F)
12|Rodersdorf|Rösmatt
12|Rodersdorf|Station
12|Witterswil|Sonnenrain
12|Witterswil|Station
13|Basel EuroAirport|Basel EuroAirport
13|Basel EuroAirport|Cargo
13|Basel EuroAirport|Verwaltung
15|Augst BL|Langgass
15|Augst BL|Stundeglas
15|Muttenz|Lachmatt
15|Pratteln Salina Raurica|Pratteln Salina Raurica
15|Pratteln|Aegelmatt
15|Pratteln|Altersheim
15|Pratteln|Bahnhof Nord
15|Pratteln|Bahnhof Süd
15|Pratteln|Bahnhofstrasse
15|Pratteln|Breiti
15|Pratteln|Chästeli
15|Pratteln|Gehrenacker
15|Pratteln|Gempenstrasse
15|Pratteln|Grüssen
15|Pratteln|Hülften
15|Pratteln|Krummeneich
15|Pratteln|Kästeli
15|Pratteln|Lindli
15|Pratteln|Längipark
15|Pratteln|Münchacker
15|Pratteln|Rankacker
15|Pratteln|Rosenmatt
15|Pratteln|Rührbergweg
15|Pratteln|Rütscheten
15|Pratteln|Saline
15|Pratteln|Schloss
15|Pratteln|Schlossstrasse
15|Pratteln|Schwimmbad
15|Pratteln|Steinhölzli
15|Pratteln|Wanne
15|Pratteln|Zentrum Grüssen
15|Pratteln|Zurlinden
200|Adelhausen (Baden)|Adler
200|Adelhausen (Baden)|Dinkelberger Hof
200|Adelhausen (Baden)|Hüsingerstraße
200|Beuggen|Abzw Karsau
200|Beuggen|Beuggen Bahnhof
200|Degerfelden|Adler
200|Degerfelden|Hagenbacherhof
200|Degerfelden|Kindergarten
200|Degerfelden|Lamm Abzw
200|Degerfelden|Lamm B316
200|Degerfelden|Sägemühle
200|Degerfelden|Wolfsgraben
200|Dossenbach|Abzw Wehr
200|Dossenbach|Niederdossenbach
200|Dossenbach|Süd
200|Eichsel|Niedereichsel
200|Grenzach|Bettingerstraße
200|Grenzach|Bärenfelsstraße
200|Grenzach|Bürgelerweg
200|Grenzach|Erlenweg
200|Grenzach|Grenzach Bahnhof
200|Grenzach|Hebelstraße
200|Grenzach|Hornrain
200|Grenzach|Im Proli
200|Grenzach|Im Rippel
200|Grenzach|Neufeld
200|Grenzach|Seidenweg
200|Grenzach|Sparkasse
200|Grenzach|Turnhalle
200|Grenzach|er Horn
200|Herten (Baden)|Bahnhofstraße
200|Herten (Baden)|Herten (Baden) Bahnhof
200|Herten (Baden)|Industrie
200|Herten (Baden)|Markhof
200|Herten (Baden)|Rathaus
200|Herten (Baden)|Schule
200|Herten (Baden)|St. Josefshaus
200|Karsau|Kapfbühlstraße 36
200|Karsau|Kreisstraße
200|Karsau|Kreuzgasse
200|Karsau|Rütte
200|Karsau|Schanzstraße
200|Karsau|Schule
200|Minseln|Adler
200|Minseln|Cafe
200|Minseln|Festhalle
200|Minseln|Feuerwehrhaus
200|Minseln|Kindergarten
200|Minseln|Kirchgasse
200|Minseln|Schloßstraße
200|Minseln|Unterminseln
200|Nollingen|Dürerstraße
200|Nollingen|Hebelhalle
200|Nollingen|Holbeinstraße
200|Nollingen|Sonne
200|Nordschwaben|Festhalle
200|Nordschwaben|Feuerwehrhaus
200|Rheinfelden (Baden)|Alu I/II
200|Rheinfelden (Baden)|Bürgerheim
200|Rheinfelden (Baden)|Deutscher Zoll
200|Rheinfelden (Baden)|Eichamtstraße
200|Rheinfelden (Baden)|Friedhof
200|Rheinfelden (Baden)|Friedrichplatz
200|Rheinfelden (Baden)|Gewerbeschule
200|Rheinfelden (Baden)|Goetheschule
200|Rheinfelden (Baden)|Goethestraße
200|Rheinfelden (Baden)|Gymnasium
200|Rheinfelden (Baden)|Haberbusch
200|Rheinfelden (Baden)|Hebelstraße
200|Rheinfelden (Baden)|Josefskirche
200|Rheinfelden (Baden)|Kapfbühl
200|Rheinfelden (Baden)|Karsau Kapfbühl
200|Rheinfelden (Baden)|Kreiskrankenhaus
200|Rheinfelden (Baden)|Müßmattstraße
200|Rheinfelden (Baden)|Oberrheinplatz
200|Rheinfelden (Baden)|Post
200|Rheinfelden (Baden)|Realschule
200|Rheinfelden (Baden)|Rheinfelden (Baden) Bahnhof
200|Rheinfelden (Baden)|Rheinfelden Busbahnhof
200|Rheinfelden (Baden)|Scheffelstraße
200|Rheinfelden (Baden)|Schildgasse
200|Rheinfelden (Baden)|Schillerschule
200|Rheinfelden (Baden)|Schwalbenstraße
200|Rheinfelden (Baden)|Seniorenwohnungen
200|Rheinfelden (Baden)|Stadtgärtnerei
200|Rheinfelden (Baden)|Wasserturm
200|Rheinfelden (Baden)|Werderstraße
200|Riedmatt|Riedmatt
200|Riedmatt|Storchen
200|Schwörstadt|Außendorf
200|Schwörstadt|Feuerwehrhaus
200|Schwörstadt|Haus Thoma
200|Schwörstadt|Kraftwerk
200|Schwörstadt|Oberdorf
200|Schwörstadt|Schwörstadt Bahnhof
200|Schwörstadt|Unterdorf
200|Warmbach|Am Hochgericht
200|Warmbach|DLRG-Wache
200|Warmbach|Eichbergstraße
200|Warmbach|Hertener Straße
200|Warmbach|Johanniterstraße
200|Warmbach|Ochsen
200|Warmbach|Riedmattenstraße
200|Warmbach|Schwimmbad
200|Warmbach|Thomaring
200|Wyhlen|Abtsmatten
200|Wyhlen|Engeltal
200|Wyhlen|Hebelschule
200|Wyhlen|Himmelspforte
200|Wyhlen|Hutmattenstraße
200|Wyhlen|Im Fallberg
200|Wyhlen|Klosterstraße
200|Wyhlen|Kraftwerk
200|Wyhlen|Oberfeldstraße
200|Wyhlen|Rührberg
200|Wyhlen|Siedlung
200|Wyhlen|Wyhlen Bahnhof
200|Wyhlen|Zentrum
20|Frenkendorf-Füllinsdorf|Frenkendorf-Füllinsdorf
20|Frenkendorf|Bächliacker
20|Frenkendorf|Dorfplatz
20|Frenkendorf|Friedhof
20|Frenkendorf|Mühlacker
20|Frenkendorf|Schule Egg
20|Füllinsdorf|Ebene
20|Füllinsdorf|Friedhofweg
20|Füllinsdorf|Giebenacherstr.
20|Füllinsdorf|Kittler
20|Füllinsdorf|Mühlematt
20|Füllinsdorf|Niederschönthal
20|Füllinsdorf|Obere Hofackerstr
20|Füllinsdorf|Rössliplatz
20|Füllinsdorf|Schönthal
20|Liestal|Abzw. Hersberg
20|Liestal|Altersheim
20|Liestal|Auf Berg
20|Liestal|Bahnhof
20|Liestal|Burg
20|Liestal|Eglisacker
20|Liestal|Elektra
20|Liestal|Fraumatt
20|Liestal|Gestadeckplatz
20|Liestal|Grammet
20|Liestal|Gräubern
20|Liestal|Hallenbad
20|Liestal|Heidenloch
20|Liestal|Im Rank
20|Liestal|Industriestrasse
20|Liestal|Kantonsspital
20|Liestal|Kessel
20|Liestal|Leisenberg
20|Liestal|Munzach
20|Liestal|Oris
20|Liestal|Radacker
20|Liestal|Ringwald
20|Liestal|Schildareal
20|Liestal|Stadion
20|Liestal|Törli
20|Liestal|Zeughaus
20|Liestal|Äussere Arisdörferstr
21|Bubendorf|Bad
21|Bubendorf|Grosstannen
21|Bubendorf|Industrie Süd
21|Bubendorf|Steingasse
21|Bubendorf|Talhaus
21|Bubendorf|Unterdorf
21|Bubendorf|Zentrum
21|Büren SO|Dorf
21|Büren SO|Gemeindehaus
21|Büren SO|Moosmatt
21|Büren SO|Unterdorf
21|Lampenberg-Ramlinsburg|Station
21|Lupsingen|Dorf
21|Lupsingen|Gewerbe
21|Lupsingen|Höfli
21|Lupsingen|Pfarrhaus
21|Lupsingen|Schützenhaus
21|Nuglar|Dorfplatz
21|Nuglar|Neumatt
21|Nuglar|Neunuglar
21|Nuglar|Orismühle
21|Nuglar|Schulhaus
21|Nuglar|St. Pantaleonstrasse
21|Ramlinsburg|Brunnacker
21|Ramlinsburg|Niderhof
21|Seltisberg|Alte Post
21|Seltisberg|Sonnenblick
21|Seltisberg|Verwaltung MZH
21|Seltisberg|Zentrum Schule
21|St. Pantaleon|Degenmatt
21|St. Pantaleon|bei den Tannen
22|Arboldswil|Dorf
22|Arboldswil|Mühletal
22|Arboldswil|Renggelts
22|Titterten|Gemeindehaus
22|Titterten|March
22|Ziefen|Diegmatt
22|Ziefen|Hofmatt
22|Ziefen|Mühlegasse
22|Ziefen|Untertal
22|Ziefen|Zentrum
23|Bretzwil|Dorf
23|Bretzwil|Eichhöhe
23|Bretzwil|Mühle
23|Bretzwil|Oberdorf
23|Bretzwil|Sabelhöhe
23|Lauwil|Dorf
23|Nunningen|Engi
23|Nunningen|Engimühle
23|Nunningen|Musslistrasse
23|Nunningen|Oberkirch
23|Nunningen|Post
23|Nunningen|Riseten
23|Nunningen|Roderis
23|Nunningen|See
23|Reigoldswil|Bündten
23|Reigoldswil|Bütschen
23|Reigoldswil|Dorfplatz
23|Reigoldswil|Gemeindezentrum
23|Reigoldswil|Hoggen
23|Reigoldswil|Linde
23|Reigoldswil|Marchmatt
24|Hölstein|Oris
24|Hölstein|Station
24|Hölstein|Süd
24|Lampenberg|Bündtenweg
24|Lampenberg|Dorf
24|Niederdorf|Hirschlang
24|Niederdorf|Station
25|Bennwil|Dorf
25|Bennwil|Obere Matten
25|Liedertswil|Dorf
25|Liedertswil|Sixfeld
25|Oberdorf BL|Dorfmatt
25|Oberdorf BL|Gritt
25|Oberdorf BL|Schulhaus
25|Oberdorf BL|Station
25|Oberdorf BL|Winkelweg
25|Oberdorf|Liedertswilerstrasse
25|Waldenburg|Bürgerschopf
25|Waldenburg|Hauenstein
25|Waldenburg|Revue Thommen
25|Waldenburg|Station
26|Langenbruck|Dorf
26|Langenbruck|Dürrenberg
26|Langenbruck|Passhöhe
26|Langenbruck|Spittel
26|Langenbruck|Unterdorf
27|Arisdorf|Hofacker
27|Arisdorf|Kreuz
27|Arisdorf|Olsbergerstrasse
27|Arisdorf|Schulhaus
27|Arisdorf|Weieren
27|Augst BL|Schwarzacker
27|Giebenach|Lindenplatz
27|Giebenach|Rainweg
27|Hersberg|Dorf
27|Hersberg|Schützen
27|Kaiseraugst|Hoffmann-La Roche
27|Kaiseraugst|Kaiseraugst
27|Kaiseraugst|Liebrüti
27|Kaiseraugst|Sagerweg
28|Itingen|Itingen
28|Lausen|Bahnhof Nord
28|Lausen|Bahnhof Süd
28|Lausen|Bettleten
28|Lausen|Furlen
28|Lausen|Furlenboden
28|Lausen|Gemeindeverwaltung
28|Lausen|Kirchstrasse
28|Lausen|Langmatt
28|Lausen|Lausen
28|Lausen|Mülizelg
28|Lausen|Ronda
28|Lausen|Stutz
28|Lausen|Ziegelmatt
300|Binzen (Kr Lörrach)|Binzen Bahnhof
300|Eimeldingen|Eimeldingen Bahnhof
300|Eimeldingen|Malzholzweg
300|Eimeldingen|Märkter Straße
300|Fischingen (Baden)|Abzweigung
300|Haltingen|Abzweigung Rebgarten
300|Haltingen|Gewerbestraße
300|Haltingen|Güterstraße
300|Haltingen|Haltingen Bahnhof
300|Haltingen|Im Rad Nord
300|Haltingen|Im Rad Süd
300|Haltingen|Markgräfler Straße
300|Haltingen|Rennemattenweg
300|Haltingen|Weinbergstraße
300|Haltingen|West
300|Haltingen|Zentrum
300|Märkt|Altrheinhalle
300|Märkt|Kirche
300|Rümmingen|Rümmingen Bahnhof
300|Weil am Rhein|Altes Rathaus
300|Weil am Rhein|Bahnhof/Zentrum
300|Weil am Rhein|Berliner Platz
300|Weil am Rhein|Blauenstraße
300|Weil am Rhein|Bühlstraße
300|Weil am Rhein|Center (Schiff)
300|Weil am Rhein|Dreiländerbrücke
300|Weil am Rhein|Friedhof
300|Weil am Rhein|Gartenstadt
300|Weil am Rhein|Grenze
300|Weil am Rhein|Grün '99/Laguna
300|Weil am Rhein|Hegenheimer Str.
300|Weil am Rhein|Kreisel Alte Str
300|Weil am Rhein|Leimgrubenstraße
300|Weil am Rhein|Marktstraße
300|Weil am Rhein|Ost Zoll
300|Weil am Rhein|Otterbach Zoll
300|Weil am Rhein|Pfädlistraße
300|Weil am Rhein|Rathaus
300|Weil am Rhein|Rebgartenweg
300|Weil am Rhein|Rosenauer Straße
300|Weil am Rhein|Schusterinsel
300|Weil am Rhein|Steinackerstraße
300|Weil am Rhein|Stettiner Straße
300|Weil am Rhein|Tullastraße
300|Weil am Rhein|Turmstraße
300|Weil am Rhein|Vitra
300|Weil am Rhein|Weil Alte Post
300|Weil am Rhein|Weil Läublinpark
300|Weil am Rhein|Weil a.R.Riedlistr./Kesselhaus
300|Weil am Rhein|Weil am Rhein Bahnhof
300|Weil am Rhein|Weil am Rhein Ost Bahnhof
300|Wittlingen (Baden)|Wittlingen Bahnhof
300|Ötlingen (Baden)|Dorfstraße
300|Ötlingen (Baden)|Schule
30|Böckten|Dorf
30|Böckten|Rohrmatt
30|Sissach|Allmend
30|Sissach|Bahnhof
30|Sissach|Bergweg
30|Sissach|Brüel
30|Sissach|Bützenen
30|Sissach|Grienmatt
30|Sissach|Güterstrasse
30|Sissach|Hinteregg
30|Sissach|Hofacker
30|Sissach|Kreuzmatt
30|Sissach|Letten
30|Sissach|Pfarrgässli
30|Sissach|Sekundarschule
30|Sissach|Sissacher Fluh
30|Sissach|Voregg
30|Thürnen|Dorf
30|Thürnen|Grabacker
30|Thürnen|Langmatt
30|Zunzgen|Büchel
30|Zunzgen|Dorf
30|Zunzgen|Neumatt
32|Diegten|Eimatt
32|Diegten|Hirschen
32|Diegten|Mühle
32|Diegten|Oberdiegten
32|Diegten|Weinburg
32|Diepflingen|Diepflingen
32|Diepflingen|Dorf
32|Gelterkinden|Bahnhof
32|Gelterkinden|Maloya
32|Gelterkinden|Musikschule
32|Gelterkinden|Mühlestett
32|Gelterkinden|Post
32|Gelterkinden|Rickenbacherstr.
32|Gelterkinden|Rohrbachweg
32|Gelterkinden|Rünenbergerbr.
32|Gelterkinden|Schwimmbad
32|Gelterkinden|obere Mühle
32|Rümlingen|Dorf
32|Rümlingen|Rümlingen
32|Sommerau|Sommerau
32|Tenniken|Dorf
32|Wittinsburg|Tschattnau
33|Nusshof|Dorf
33|Nusshof|Hübel
33|Wintersingen|Abzw. Nusshof
33|Wintersingen|Blumatt
33|Wintersingen|Breitenhof
33|Wintersingen|Oberdorf
33|Wintersingen|Steindler
33|Wintersingen|Unterdorf
34|Buus|Aufgend
34|Buus|Buuseregg
34|Buus|Dorf
34|Buus|Tagungszentrum Waldegg
34|Buus|Turnhalle
34|Buus|Untere Farnsburg
34|Hemmiken|Dorf
34|Hemmiken|Friedhof
34|Hemmiken|Junkerschloss
34|Hemmiken|Stiegelmatt
34|Kilchberg BL|Gemeindehaus
34|Ormalingen|Hemmikerstrasse
34|Ormalingen|Oberdorf
34|Ormalingen|Schulhaus
34|Ormalingen|Unterdorf
34|Ormalingen|Zwischbach
34|Rickenbach BL|Hinterdorf
34|Rickenbach BL|Weier
34|Rothenfluh|Asphof
34|Rothenfluh|Hirschengasse
34|Rothenfluh|Säge
34|Rünenberg|Frohe Aussicht
34|Rünenberg|Mitteldorf
34|Rünenberg|Unterdorf
34|Tecknau|Bahnhof
34|Tecknau|Dorf
34|Tecknau|Mitteldorf
34|Tecknau|Tecknau Sportplatz
34|Wenslingen|Hinterdorf
34|Wenslingen|Mooshof
34|Wenslingen|Vorderdorf
34|Zeglingen|Oberdorf
34|Zeglingen|Sagi
34|Zeglingen|Unterdorf
35|Buckten|Buckten
35|Buckten|Dorf
35|Buckten|Sonnengasse
35|Eptingen|Edelweiss
35|Eptingen|Gemeindeplatz
35|Häfelfingen|Bad Ramsach
35|Häfelfingen|Dorf
35|Häfelfingen|Egg
35|Häfelfingen|Rebenrank
35|Häfelfingen|Weidweg
35|Känerkinden|Dorf
35|Känerkinden|Mehrzweckhalle
35|Läufelfingen|Bahnhof
35|Läufelfingen|Dorf
35|Läufelfingen|Herrenmatt
35|Wittinsburg|Bodenacher
35|Wittinsburg|Chamber
36|Anwil|Ausserdorf
36|Anwil|Dorf
36|Anwil|Talweiher
36|Kienberg|Hirschen
36|Kienberg|Kreuz
36|Oltingen|Lehmatt
36|Oltingen|Postplatz
36|Oltingen|Schulhaus
36|Salhöhe|Salhöhe
37|Maisprach|Dorf
37|Maisprach|Hofmet
400|Bad Bellingen|Bad Bellingen Bahnhof
400|Bad Bellingen|Hertinger Straße
400|Bad Bellingen|Markushof
400|Bad Bellingen|Römerstraße
400|Bad Bellingen|Thermalbad
400|Bamlach|Bamlach
400|Blansingen|Alemannnenstraße
400|Blansingen|Brunnen
400|Blansingen|Römerstraße
400|Efringen-Kirchen|Efringen-Kirchen Bahnhof
400|Efringen-Kirchen|Hauptstraße
400|Efringen-Kirchen|Kapfrain
400|Efringen-Kirchen|Rathaus
400|Egringen|Abzweigung
400|Egringen|Kanderner Straße
400|Egringen|Rathaus
400|Fischingen (Baden)|Kirchplatz
400|Hertingen (Baden)|Hauptstraße
400|Hertingen (Baden)|Kinderhaus Engels
400|Huttingen|Abzweigung
400|Huttingen|Huttingen
400|Istein|Istein Bahnhof
400|Istein|Neue Straße
400|Istein|Rathaus
400|Kleinkems|Kleinkems Bahnhof
400|Kleinkems|Rathaus
400|Kleinkems|Rheinstraße
400|Liel|Denkmal
400|Liel|Fambergstraße
400|Liel|Krone
400|Mappach (Kr LÖ)|Mappach
400|Mauchen (Markgräferl|Mauchen Berner
400|Maugenhard|Abzweigung
400|Niedereggenen|Oberdorf
400|Niedereggenen|Unterdorf
400|Obereggenen|Rathaus
400|Obereggenen|WG
400|Rheinweiler|Kapellengrün
400|Rheinweiler|Ort
400|Rheinweiler|Rheinweiler Bahnhof
400|Schliengen|Altinger Straße
400|Schliengen|Am Sonnenstück
400|Schliengen|Blankenhorn
400|Schliengen|Eisenbahnstraße
400|Schliengen|Liel Sonne
400|Schliengen|Schallsi. Kreuzung
400|Schliengen|Schliengen Bahnhof
400|Tannenkirch|Abzweigung
400|Tannenkirch|Ochsen
400|Welmlingen|Welmlingen
400|Wintersweiler|Wintersweiler
40|Rheinfelden|Alte Saline
40|Rheinfelden|Altersheim
40|Rheinfelden|Augarten Zentrum
40|Rheinfelden|Bahnhof
40|Rheinfelden|Engerfeld
40|Rheinfelden|Eremitage
40|Rheinfelden|F.J. Dietschy-Weg
40|Rheinfelden|Flossländeweg
40|Rheinfelden|Kloos
40|Rheinfelden|Pappelnweg
40|Rheinfelden|Parkresort
40|Rheinfelden|Post
40|Rheinfelden|Regionalspital
40|Rheinfelden|Reha
40|Rheinfelden|Salmen-Park
40|Rheinfelden|Salzbodenstrasse
40|Rheinfelden|Spitalhalde
40|Rheinfelden|Spitaltreppe
40|Rheinfelden|Stadtpark
40|Rheinfelden|Strandbad
40|Rheinfelden|Töpferweg
40|Rheinfelden|Waldfriedhof
40|Rheinfelden|Weiherfeld
41|Möhlin|Aeschengasse
41|Möhlin|Bahnhof
41|Möhlin|Bata Park
41|Möhlin|Bäumlimatt Mitte
41|Möhlin|Bäumlimatt Ost
41|Möhlin|Dammstrasse
41|Möhlin|Efeuweg
41|Möhlin|Helvetierstrasse
41|Möhlin|Hölzlistrasse
41|Möhlin|Industriestrasse
41|Möhlin|Kanzleistrasse
41|Möhlin|Kleemattstrasse
41|Möhlin|Obermatt
41|Möhlin|Post
41|Möhlin|Schallen
41|Möhlin|Schwimmbad
41|Möhlin|Sportzentrum
41|Möhlin|Unter der Halde
41|Möhlin|Volg-Riburg
41|Möhlin|Zeiningerstrasse
42|Mumpf|Adlerplatz
42|Mumpf|Ankengasse
42|Mumpf|Bahnhofstrasse
42|Mumpf|Dorf
42|Mumpf|Mumpf
42|Wallbach|Friedhof
42|Wallbach|Gemeindehaus
42|Wallbach|Rheinstrasse
42|Zeiningen|Ausserdorf
42|Zeiningen|Bernet
42|Zeiningen|Mitteldorf
42|Zeiningen|Unterdorf
43|Eiken|Eiken
43|Eiken|Industriezone Rütti
43|Eiken|Ost
43|Eiken|Poststrasse
43|Eiken|West
43|Münchwilen AG|Dell
43|Münchwilen AG|Dorfplatz
43|Sisseln AG|Breitenacher
43|Sisseln AG|DSM
43|Sisseln AG|Syngenta
43|Sisseln AG|Unterdorf
43|Stein AG|Bahnhofstrasse
43|Stein AG|Kreuzstrasse
43|Stein AG|Novartis
43|Stein AG|Rüchligstrasse
43|Stein-Säckingen|Bahnhof
43|Zuzgen|Gemeindezentrum
43|Zuzgen|Mühle
43|Zuzgen|Niederhofen
43|Zuzgen|Oberdorf
44|Hellikon|Ausserdorf
44|Hellikon|Mitteldorf
44|Hellikon|Unterdorf
44|Obermumpf|Alte Post
44|Obermumpf|Ausserdorf
44|Obermumpf|Bündtematt
44|Schupfart|Abzw. Flugplatz
44|Schupfart|Dorf
44|Schupfart|Mühle
44|Schupfart|Unterdorf
44|Wegenstetten|Abzw. Schupfart
44|Wegenstetten|Mitteldorf
44|Wegenstetten|Oberdorf
45|Magden|Lanzenberg
45|Magden|Post
45|Magden|Schwimmbad
45|Magden|Unterdorf
45|Olsberg|Chloster
45|Olsberg|Mitteldorf
45|Olsberg|Schönenbühl
45|Olsberg|Vorstadt
500|Feuerbach (Baden)|Feuerbach
500|Hammerstein (Baden)|Abzweigung Bhf.
500|Hammerstein (Baden)|Hammerstein Bahnhof
500|Holzen (Baden)|Friedhof
500|Kandern|Abzw. Tal-/Bühlstraße
500|Kandern|Blumenplatz
500|Kandern|Bösigerstraße
500|Kandern|Holzen Rathaus
500|Kandern|Kandern Bahnhof
500|Kandern|Kandern Busbahnhof
500|Kandern|Möbelfabrik Vollmer
500|Kandern|Schulzentrum
500|Kandern|Spinnerei
500|Kandern|St.Johannisbreite
500|Kandern|Staiggasse
500|Kandern|Waldeck
500|Malsburg|Marzell Hirschen
500|Malsburg|Marzell Kranz
500|Malsburg|Marzell Steinbruch
500|Malsburg|Marzell Vogelbacherst
500|Marzell|Abzweigung Lipple
500|Marzell|Alte Mühle
500|Marzell|Fachklinik Kandertal
500|Marzell|Kaltenbacher Brücke
500|Marzell|Katholische Kirche
500|Marzell|Lütschenbacher Brücke
500|Marzell|Ort
500|Riedlingen (Baden)|Abzweigung Bad
500|Riedlingen (Baden)|Dorfstraße
500|Riedlingen (Baden)|Erlenboden
500|Riedlingen (Baden)|Milchhaus
500|Sitzenkirch|Engel
500|Tannenkirch|Kinderschule
500|Wollbach (Kr LÖ)|Wollbach Bahnhof
50|Frick|Abzw. Ittenthal
50|Frick|Bahnhof
50|Frick|Bänihübel
50|Frick|Ebnet
50|Frick|Firma Müller
50|Frick|Neumatt
50|Frick|Oberdorf
50|Frick|Unterdorf
50|Gipf-Oberfrick|Brücke
50|Gipf-Oberfrick|Rösslibrücke
50|Gipf-Oberfrick|alte Post
50|Oeschgen|Brückenwaage
50|Oeschgen|Gemeindehaus
50|Oeschgen|Hinterdorf
51|Asp AG|Abzw.
51|Benkerjoch|Passhöhe
51|Densbüren|Ausserdorf
51|Densbüren|Breite
51|Densbüren|Gemeindehaus
51|Oberhof|Adlerplatz
51|Oberhof|Benkenhöfe
51|Oberhof|Rohr
51|Staffelegg|Passhöhe
52|Kaisten|Eigenmatt
52|Kaisten|Gemeindehaus
52|Kaisten|Kaisterberg
52|Kaisten|Lümberg
52|Kaisten|Ritanne
52|Kaisten|Steigstich
52|Kaisten|Unterdorf
52|Laufenburg|Bahnhof
52|Laufenburg|Blauen
52|Laufenburg|Kreisschule
52|Laufenburg|Regionalspital
52|Laufenburg|Werkstrasse
53|Hornussen|Oberdorf
53|Hornussen|Unterdorf
53|Ittenthal|Dorfmitte
53|Ittenthal|Rüttiweg
54|Herznach|Oberherznach
54|Herznach|Post
54|Ueken|Gemeindehaus
54|Ueken|Unterdorf
54|Ueken|Zeihen Abzw.
54|Wittnau|Erlenhof
54|Wittnau|Hofmatt
54|Wittnau|Mitteldorf
54|Wittnau|Obere Gasse
54|Wittnau|alte Post
54|Wölflinswil|Dorfplatz
54|Wölflinswil|Mühlmatt
54|Wölflinswil|Unterdorf
56|Obersulz|Hauptstrasse
56|Rheinsulz|Rheinsulz Dorf
56|Sulz AG|Bütz
56|Sulz AG|Leidikon
56|Sulz AG|Milchhüsli
56|Sulz AG|Mitteldorf
56|Sulz AG|Roos
57|Bözen|Ausserdorf
57|Bözen|Mitteldorf
57|Effingen|Dorf
57|Effingen|Schwerzbrünneli
57|Elfingen|Hiltematt
57|Zeihen|Abzw. Station Effingen
57|Zeihen|Dorf
57|Zeihen|Hohbächli
57|Zeihen|Stauftel
58|Etzgen|Dorf
58|Etzgen|Rheintalstrasse
58|Etzgen|Schulhaus
58|Mettau|Kirche
58|Mettau|Linde
58|Oberhofen AG|Ausserdorf
58|Oberhofen AG|Kreuz
58|Schwaderloch|Bahnhof
58|Wil AG|Ausserdorf
58|Wil AG|Mitteldorfstrasse
58|Wil AG|Steinhof
59|Bürersteig|Bürersteig Passhöhe
59|Gansingen|Dorfplatz
59|Gansingen|Oberbüren
59|Gansingen|Oberdorf
59|Gansingen|Unterbüren
59|Hottwil|Gassweg
59|Hottwil|Wendeplatz
600|Böllen|Böllen
600|Bürchau|Gemeindezentrum
600|Bürchau|Haus 42
600|Bürchau|Kastel
600|Bürchau|Sägemättle
600|Demberg|Abzweigung
600|Eichen (Baden)|Abzweigung
600|Elbenschwand|Abzweigung
600|Endenburg|Oberdorf
600|Endenburg|Rathaus
600|Endenburg|Schule
600|Enkenstein|Enkenstein
600|Fahrnau|Fahrnau Bahnhof
600|Fahrnau|Hauptstraße/Edeka
600|Fahrnau|Hauptstraße/Feuerwehr
600|Fahrnau|Hegnestraße
600|Fahrnau|Hirscheneck
600|Fahrnau|Ost
600|Fahrnau|Rosengarten
600|Fahrnau|Schulstraße
600|Fahrnau|Schustergasse
600|Fahrnau|Silberbrünnle
600|Fahrnau|Stabhalter-Flury-Str.
600|Fahrnau|Werderstraße
600|Gersbach (Baden)|Ebnet
600|Gersbach (Baden)|Post
600|Glashütten (Hasel)|Abzweigung
600|Gündenhausen|Gündenhausen
600|Gündenhausen|Hohe-Flum-Str.
600|Hasel|Abzweigung
600|Hasel|Dorfplatz
600|Hasel|Wegscheide
600|Hausen im Wiesental|Hausen Autokabel
600|Hausen im Wiesental|Hausen Bf (Bus)
600|Hausen im Wiesental|Hausen Eisenwerk
600|Hausen im Wiesental|Hausen Lehacker
600|Hausen im Wiesental|Hausen Ort Bündtenfeldstraße
600|Hausen im Wiesental|Hausen Ort Mühle
600|Hausen im Wiesental|Hausen Ort Rathaus
600|Hausen im Wiesental|Hausen Tor-/Bergwerkstr.
600|Hausen-Raitbach|Hausen-Raitbach Bahnhof
600|Heubronn|Mittelheubronn
600|Heubronn|Vorderheubronn
600|Hofen (Steinen)|Im Steinenberg
600|Hofen (Steinen)|Kirche
600|Hofen (Steinen)|Pflug
600|Hohenegg (Baden)|Burstel
600|Hohenegg (Baden)|Hohenegg
600|Holl (Baden)|Holl
600|Hägelberg|Mittlere Dorfstaße
600|Hägelberg|Untere Dorfstraße
600|Höllstein|Friedrichstraße
600|Höllstein|Neue Straße
600|Höllstein|Schule
600|Hüsingen|Hüsingen
600|Kandern|Platzhof Jugendherberge
600|Kandern|Scheideck
600|Kirchhausen (Kr LÖ)|Kirchhausen
600|Kürnberg (Schopfhm.)|Kürnberg
600|Langenau (Schopfhm.)|Friedhof
600|Langenau (Schopfhm.)|Inselstraße
600|Langenau (Schopfhm.)|Rathaus
600|Langensee (Kr LÖ)|Ort
600|Langensee (Kr LÖ)|Ost
600|Langensee (Kr LÖ)|ehem. Schule
600|Lehnacker|Lehnacker
600|Maulburg|Blostweg
600|Maulburg|Firma Busch
600|Maulburg|Maulburg Bahnhof
600|Maulburg|Rathaus
600|Maulburg|Teichmattstraße
600|Maulburg|Volksbank
600|Neuenweg (Kr LÖ)|Haldenhof
600|Neuenweg (Kr LÖ)|Kreuzweg
600|Neuenweg (Kr LÖ)|Neuenweg
600|Oberhäuser (Baden)|Abzweigung
600|Raich|Oberdorf
600|Raich|Raich
600|Ried (Raich)|Ried
600|Sallneck|Abzweigung
600|Sallneck|Ort
600|Sattelhof (Baden)|Abzweigung
600|Schlächtenhaus|Schlächtenhaus
600|Schlächtenhaus|Schule
600|Schopfheim|Berufsakademie
600|Schopfheim|Dreistern
600|Schopfheim|Ebertschule
600|Schopfheim|Feldbergstr./Post
600|Schopfheim|Feldbergstr/Bühlmat
600|Schopfheim|Friedhof
600|Schopfheim|Hebelstr./Vicemoos
600|Schopfheim|Hebelstraße
600|Schopfheim|Hohe-Flum-Straße
600|Schopfheim|Im Grund
600|Schopfheim|Lusweg/Blauenstraße
600|Schopfheim|Marktpl. / Rath.
600|Schopfheim|Schlattholzstraße
600|Schopfheim|Schlechtbach Auerhahn
600|Schopfheim|Schlechtbach Eckhag
600|Schopfheim|Schopfheim Bahnhof
600|Schopfheim|Schopfheim Busbahnhof
600|Schopfheim|Wehratalsäge
600|Schopfheim|Wehrer Straße
600|Schwand (Tegernau)|Abzweigung
600|Schwand (Tegernau)|Schwand
600|Schwand (Tegernau)|Unterdorf
600|Schweigmatt|Abzweigung
600|Steinen (Kr Lörrach)|Egertenstraße
600|Steinen (Kr Lörrach)|Kandernerstraße
600|Steinen (Kr Lörrach)|Kirchstraße
600|Steinen (Kr Lörrach)|Lörracherstraße
600|Steinen (Kr Lörrach)|Rathaus
600|Steinen (Kr Lörrach)|Schule
600|Steinen (Kr Lörrach)|Schwimmbad
600|Steinen (Kr Lörrach)|Steinen Bahnhof
600|Steinen (Kr Lörrach)|Steinenbachbrücke
600|Stockmatt|Feriendorf
600|Stockmatt|Stockmatt
600|Tegernau (Baden)|Besengasse
600|Tegernau (Baden)|Hauptschule
600|Tegernau (Baden)|Niedertegernau
600|Tegernau (Baden)|Niedertegernau Ort
600|Tegernau (Baden)|Tegernau
600|Weitenau (Baden)|Außendorf
600|Weitenau (Baden)|Fahrnbuck
600|Weitenau (Baden)|Schillighof
600|Weitenau (Baden)|Schule
600|Weitenau (Baden)|Vogelpark
600|Wiechs (Schwarzw)|An der Halden
600|Wiechs (Schwarzw)|Bachtalstr. / Röthweg
600|Wiechs (Schwarzw)|Kapellen/Silberrankstr.
600|Wiechs (Schwarzw)|Kreispflegeheim
600|Wiechs (Schwarzw)|Post
600|Wiechs (Schwarzw)|Rebacker
600|Wiechs (Schwarzw)|Rheinf./An der Halden
600|Wies (Schwarzw)|Stauweiher
600|Wies (Schwarzw)|Wies
600|Wieslet|Schule
600|Wieslet|Sparkasse
60|Duggingen|Duggingen
60|Duggingen|Seewenstrasse
60|Grellingen|Bahnhof
60|Grellingen|Neutal
60|Grellingen|Seefeld
61|Himmelried|Dorf
61|Himmelried|Kastel
61|Himmelried|Kastelhöhe
61|Himmelried|Schindelboden
61|Himmelried|Schulhaus
61|Himmelried|Steffenplatz
61|Himmelried|Waldeck
61|Himmelried|vorderer Igraben
61|Seewen SO|Bretzwilerstrasse
61|Seewen SO|Bödeli
61|Seewen SO|Herrenmatt
61|Seewen SO|Löhr
61|Seewen SO|Musikautomaten
61|Seewen SO|Rechtenberg
61|Seewen SO|Seetalhöhe
61|Seewen SO|Säge
61|Seewen SO|Zelgli
62|Gempen|Dorf
62|Gempen|Sonnhalde
62|Gempen|Steinacker
62|Hochwald|Dorfzentrum
62|Hochwald|Rest. Rössli
62|Hochwald|Ziegelschüren
65|Blauen|Dorfplatz
65|Dittingen|Buchholz
65|Dittingen|Dorf
65|Dittingen|Himmelrich
65|Nenzlingen|Dorfplatz
65|Nenzlingen|Unterdorf
66|Burg im Leimental|Dorfplatz
66|Challhöchi|Challhöchi
66|Mariastein|Abzw. Rotberg
66|Mariastein|Kloster
66|Metzerlen|Allmendhalle
66|Metzerlen|Burgstrasse
66|Metzerlen|Challstrasse
66|Metzerlen|Dorf
700|Adelsberg (Kr LÖ)|Adelsberg
700|Aftersteg|Aftersteg/Wasserfall
700|Aitern|Abzweigung
700|Aitern|Rößle
700|Atzenbach|Atzenbach
700|Brand (Schönau)|Schönau Brand
700|Brandenberg/Todtnau|Brandenberg Hirschen
700|Brandenberg/Todtnau|Brandenberg Siedlung
700|Brandenberg/Todtnau|Brandenberg Wiesenstraße
700|Fahl|Abzw. Todtnauerhütte
700|Fahl|Lawine
700|Fahl|Skilift
700|Fröhnd (Schwarzw)|Unterkastel
700|Fröhnd (Schwarzw)|Wühre
700|Geschwend (Baden)|(Baden) Mättlestr.
700|Geschwend (Baden)|(Baden) Ortsmitte
700|Geschwend (Baden)|(Baden) Schule
700|Geschwend (Baden)|(Baden) Unterdorf
700|Gresgen|Rathaus
700|Holzinshaus|Aitern Holzinshaus
700|Häg-Ehrsberg|Ehrsberg
700|Häg-Ehrsberg|Häg Tanne
700|Häg-Ehrsberg|Hägermühle
700|Mambach|Brücke
700|Mambach|Mambach
700|Mambach|Mühlschau
700|Mambach|Silbersau
700|Muggenbrunn|Grüner Baum
700|Muggenbrunn|Säge
700|Multen (Baden)|Belchenbahn
700|Multen (Baden)|Multen
700|Obermulten|Aitern Obermulten
700|Präg|Abzw Präger Böden
700|Präg|Hinterdorf
700|Präg|Hirschen
700|Präg|Rathaus
700|Rohmatt|Moosmatt
700|Rohmatt|Rohmatt
700|Schlechtnau|Schlechtnau
700|Schönau (Schwarzw)|Buchenbrandschule
700|Schönau (Schwarzw)|Friedhof
700|Schönau (Schwarzw)|Zentrum
700|Schönenbuchen|Schönau Schönenbuchen
700|Todtnauberg|Hangloch
700|Todtnauberg|Rathaus
700|Todtnauberg|Sternen
700|Todtnau|Poche
700|Todtnau|Schönauerstraße
700|Todtnau|Sonnhalde
700|Todtnau|Todtnau Busbahnhof
700|Utzenfeld|Engel
700|Utzenfeld|Finstergrund
700|Utzenfeld|Königshütte
700|Utzenfeld|Reiterhof
700|Utzenfeld|Schule
700|Utzenfeld|Wiese
700|Wembach (Baden)|Wembach
700|Wieden (Schwarzw)|Hirschen
700|Wieden (Schwarzw)|Hohtann
700|Wieden (Schwarzw)|Hüttbach Rütte
700|Wieden (Schwarzw)|Ungendwieden
700|Wieden (Schwarzw)|Wiedenmatt
700|Wieden (Schwarzw)|Wiedenrütte
700|Wieden (Schwarzw)|er Eck
700|Zell im Wiesental|Zell (W) Grönland
700|Zell im Wiesental|Zell (W) Krankenhaus
700|Zell im Wiesental|Zell (W) Schopfheimerstraße
700|Zell im Wiesental|Zell (W) Schwarznau
700|Zell im Wiesental|Zell (W) Schönauerstraße
700|Zell im Wiesental|Zell (W) Wilder Mann
700|Zell im Wiesental|Zell Reisebüro Heizmann
700|Zell im Wiesental|Zell i.W. Bahnhof
70|Breitenbach|Bandfabrik
70|Breitenbach|Dorfplatz
70|Breitenbach|Ebne
70|Breitenbach|Grien
70|Breitenbach|Margrieben
70|Breitenbach|Oberdorf
70|Breitenbach|TCS Rastplatz
70|Brislach|Dorf
70|Brislach|Lärchenweg
70|Brislach|Oberdorf
70|Büsserach|Alte Mühle
70|Büsserach|Niederfeld
70|Büsserach|Schulhaus
70|Büsserach|Ziegelhütte
70|Dittingen|Industriezone Ried
70|Laufen|Bromberg
70|Laufen|Delsbergerstrasse
70|Laufen|Katholische Kirche
70|Laufen|Laufen
70|Laufen|Ricola/Spilag
70|Laufen|Stedtli
70|Laufen|Wahlenstrasse
70|Laufen|Wandplattenfabrik
70|Wahlen b. Laufen|Oberdorf
70|Wahlen b. Laufen|Petersplatz
70|Wahlen b. Laufen|Traube
70|Wahlen b. Laufen|Unterdorf
70|Wahlen b. Laufen|Weihern
70|Zwingen|Bahnhof
70|Zwingen|Laufenstrasse
70|Zwingen|Nenzlingenmatten
70|Zwingen|Schulhaus
70|Zwingen|Schützenhaus
70|Zwingen|Strengenfeld
73|Bärschwil|Dorf
73|Bärschwil|Hölzlirank
73|Bärschwil|Oberdorf
73|Bärschwil|Station
73|Grindel|Mitte
73|Grindel|Oberdorf
73|Grindel|Unterdorf
73|Liesberg|Bebrunnenmatten
73|Liesberg|Dorfplatz
73|Liesberg|Ochsengasse
73|Liesberg|Riederwald
73|Liesberg|Seemättli
73|Liesberg|Station
73|Röschenz|Dorfplatz
73|Röschenz|In der Eich
73|Röschenz|Kohlrütti
73|Röschenz|Mühle
73|Röschenz|Oberdorf
73|Röschenz|Unterdorf
74|Kleinlützel|Chlösterli
74|Kleinlützel|Frohmatt
74|Kleinlützel|Huggerwald
74|Kleinlützel|Niedermatt
74|Kleinlützel|Ring
74|Kleinlützel|Schlossfabrik
74|Kleinlützel|Schulhaus
74|Kleinlützel|Stollen
74|Kleinlützel|Ziegelscheune
74|Kleinlützel|Ölibächli
75|Ederswiler|Jurastrasse
75|Kiffis|Les Forges (F)
75|Roggenburg|Abzw. Löwenburg
75|Roggenburg|Dorf
75|Roggenburg|Missionskreuz
75|Roggenburg|Neuhus
75|Roggenburg|Neumühle
75|Roggenburg|Sägemühle
76|Beinwil SO|Bachmättli
76|Beinwil SO|Kloster
76|Beinwil SO|Neuhüsli
76|Beinwil SO|Oberbeinwil
76|Beinwil SO|Oberbuchen
76|Beinwil SO|Reh
76|Beinwil SO|Schachen
76|Erschwil|Dorf
76|Erschwil|St. Benedikt
76|Passwang|Passwang
78|Fehren|Postmuseum
78|Fehren|Steinenbühlhöhe
78|Meltingen|Gemeindezentrum
78|Meltingen|Meltingerbrücke
78|Zullwil|Dorf
78|Zullwil|Gilgenberg
"""#
}
