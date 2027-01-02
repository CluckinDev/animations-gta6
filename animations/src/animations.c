/* Animations : inscrit le dossier scripts/ de ce mod auprès de VISE, et fait compter une séance de sport dans l'appli Fitness du jeu.
 *
 * Le script dépose {"request":{"id":n,"skill":0|1,"who":0|1}} (0 force, 1 cardio ; 0 Jason, 1 Lucia) dans son fichier vise.storage.
 * Ce module ajoute alors une séance à la fiche physique que tient le jeu, comme après un vrai exercice : au plus 3 par niveau, et jamais
 * le niveau lui-même, que le jeu fait passer à la séance suivante dans une salle. Les points d'une séance ne sont pas inventés : le module
 * regarde ce que le jeu donne pour une vraie séance, le retient, et donne autant.
 *
 * Emplacement et forme de la fiche : Kerosene (MIT, ACDevkit ; Daniel210191, codeApe-7, Syarx), par le menu de VISE (MIT).
 * mod.toml doit contenir requires = ["vise"].
 * Compiler : cc -shared -fPIC -O2 -Wall -Wextra -fvisibility=hidden animations.c -o ../libanimations.so
 */
#include "pengvin_mod.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define LOG(h, niveau, texte) (h)->log((h)->ctx, (niveau), PENGVIN_UTF8_LIT(texte))

#define RVA_BASE   0x0ABCE178u /* mémoire des scripts du jeu (1.0.2.1) */
#define RVA_TAILLE 0x0ABCE1B0u
#define RVA_TYPE   0x0ABC4750u
#define MORCEAU 65536u
#define PAR_IMAGE 4 /* morceaux lus par image */

static const uint32_t QUI[2] = {0x072B3FF4u, 0xD058819Fu};
static const uint32_t PORTEE[2] = {0x25350E5Cu, 0xB3634B85u};
static const char *NOM[2] = {"strength", "cardio"};

typedef struct { int32_t niveau, points, seances; } Valeur;
typedef struct { uint32_t qui; int32_t corps, poids, poids_points; float poids_delta; Valeur v[2]; int32_t focus[2], date; } Fiche;
typedef struct { uint64_t type; uint32_t n, place; uint64_t pas, drapeaux, desc; } Table;
typedef struct { uint64_t case_, cle, a; } Entree;
typedef struct { uint8_t avant[12]; uint32_t qui, rang, portee; uint8_t reste[56]; uint64_t fiche; } Proprio;
_Static_assert(sizeof(Table) == 40 && sizeof(Entree) == 24 && offsetof(Proprio, fiche) == 0x50 && offsetof(Fiche, v) == 20, "forme de la fiche");

static const pengvin_host_api_t *hote;
static char demande[4096], appris[4096];
static long dernier = -1;
static bool pret;
static double horloge, attente, reprise = 20.0;
static uint64_t base, taille, curseur;
static uint64_t ou[2];       /* adresse des fiches */
static uint64_t vue[2];      /* trouvées pendant ce passage */
static bool double_[2];
static Valeur avant[2][2];
static bool connu[2];
static int32_t donne[2];     /* points d'une vraie séance, 0 : pas encore vu */
static int en_cours = -1, en_cours_qui;
static double depuis;
static uint8_t tampon[MORCEAU];

static void noter(pengvin_log_level_t niveau, const char *texte) {
    hote->log(hote->ctx, niveau, (pengvin_utf8_t){(const uint8_t *)texte, strlen(texte)});
}
static bool lire(uint64_t a, void *out, size_t n) {
    return a >= 0x10000 && a < 0x7FFFFFFFF000ull && hote->memory.read((uintptr_t)a, out, n);
}
static bool dedans(uint64_t a, size_t n) { return a >= base && n <= taille && a - base <= taille - n; }

static bool saine(const Fiche *f, int qui) {
    if (f->qui != QUI[qui] || f->poids < 0 || f->poids > 3 || f->corps < 0 || f->corps > 19) return false;
    for (int i = 0; i < 2; i++) {
        const Valeur v = f->v[i];
        if (v.niveau < 0 || v.niveau > (qui == 1 && i == 0 ? 4 : 3) || v.points < 0 || v.seances < 0 || v.seances > 3) return false;
    }
    return f->focus[0] >= 0 && f->focus[0] <= 3 && f->focus[1] >= 0;
}

static void examiner(uint64_t a) {
    Table t;
    if (!dedans(a, sizeof t) || !lire(a, &t, sizeof t) || t.type != hote->title_base + RVA_TYPE || t.pas != sizeof(Entree) || t.n == 0 ||
        t.n > t.place || t.place > 256 || !dedans(a, sizeof t + t.place * sizeof(Entree))) return;
    for (uint32_t i = 0; i < t.place; i++) {
        Entree e;
        if (!lire(a + sizeof t + i * sizeof e, &e, sizeof e)) return;
        for (int q = 0; q < 2; q++) {
            Proprio p;
            Fiche f;
            if (e.cle != QUI[q] || !dedans(e.a, sizeof p) || !lire(e.a, &p, sizeof p) || p.qui != QUI[q] || p.rang != (uint32_t)q ||
                p.portee != PORTEE[q] || !dedans(p.fiche, 8 + sizeof f) || !lire(p.fiche + 8, &f, sizeof f) || !saine(&f, q)) continue;
            if (vue[q] && vue[q] != p.fiche + 8) double_[q] = true;
            vue[q] = p.fiche + 8;
        }
    }
}

static void oublier(void) { ou[0] = ou[1] = vue[0] = vue[1] = 0; double_[0] = double_[1] = connu[0] = connu[1] = false; curseur = 0; }

static void chercher(void) {
    uint64_t b = 0, n = 0;
    if (!lire(hote->title_base + RVA_BASE, &b, 8) || !lire(hote->title_base + RVA_TAILLE, &n, 8) || n < 4096 || n > (64u << 20) || b < 0x10000) { oublier(); return; }
    if (b != base || n != taille) { oublier(); base = b; taille = n; }
    if ((ou[0] && ou[1]) || horloge < reprise) return;
    const uint64_t type = hote->title_base + RVA_TYPE;
    for (int k = 0; k < PAR_IMAGE && curseur < taille; k++) {
        const size_t m = taille - curseur < MORCEAU ? (size_t)(taille - curseur) : MORCEAU;
        if (lire(base + curseur, tampon, m)) {
            for (size_t i = 0; i + 8 <= m; i += 8) {
                uint64_t x;
                memcpy(&x, tampon + i, 8);
                if (x == type) examiner(base + curseur + i);
            }
        }
        curseur += m;
    }
    if (curseur < taille) return;
    for (int q = 0; q < 2; q++) {
        ou[q] = double_[q] ? 0 : vue[q];
        vue[q] = 0; double_[q] = false;
    }
    curseur = 0;
    static int dit = -1;
    const int n_vues = (ou[0] != 0) + (ou[1] != 0);
    reprise = horloge + 60.0;
    if (n_vues != dit) noter(PENGVIN_LOG_INFO, n_vues == 2 ? "fitness : fiches trouvées" : n_vues ? "fitness : une seule fiche trouvée" : "fitness : aucune fiche trouvée");
    dit = n_vues;
}

static bool fiche(int q, Fiche *f) {
    if (ou[q] && lire(ou[q], f, sizeof *f) && saine(f, q)) return true;
    ou[q] = 0; connu[q] = false;
    return false;
}

static void retenir(void) {
    FILE *f = fopen(appris, "wb");
    if (f) { fprintf(f, "%d %d\n", donne[0], donne[1]); fclose(f); }
}

/* Ce que le jeu change lui-même dans la fiche : c'est ainsi qu'on apprend ce que vaut une vraie séance. */
static void observer(void) {
    for (int q = 0; q < 2; q++) {
        Fiche f;
        if (!fiche(q, &f)) continue;
        for (int i = 0; connu[q] && i < 2; i++) {
            const Valeur a = avant[q][i], b = f.v[i];
            if (!memcmp(&a, &b, sizeof a)) continue;
            char t[160];
            snprintf(t, sizeof t, "fitness : le jeu change %s de %s : niveau %d->%d, points %d->%d, séances %d->%d", NOM[i], q ? "Lucia" : "Jason",
                     a.niveau, b.niveau, a.points, b.points, a.seances, b.seances);
            noter(PENGVIN_LOG_INFO, t);
            if (b.niveau == a.niveau && b.seances == a.seances + 1 && b.points > a.points) { donne[i] = b.points - a.points; retenir(); }
        }
        memcpy(avant[q], f.v, sizeof avant[q]);
        connu[q] = true;
    }
}

static void repondre(const char *r) {
    char json[96];
    const int n = snprintf(json, sizeof json, "{\"name\":\"animations.sport\",\"payload\":{\"state\":\"%s\"}}", r);
    if (n > 0 && n < (int)sizeof json)
        hote->events.emit(hote->events.ctx, PENGVIN_UTF8_LIT("vise:emit_event"), (pengvin_utf8_t){(const uint8_t *)json, (size_t)n}, 0);
}

static void compter(int i, int q) {
    Fiche f;
    char t[160];
    if (!fiche(q, &f)) return;
    Valeur v = f.v[i];
    const uint64_t a = ou[q] + offsetof(Fiche, v) + (uint64_t)i * sizeof v;
    en_cours = -1;
    if (v.seances >= 3) { noter(PENGVIN_LOG_INFO, "fitness : 3 séances déjà, le niveau suivant se passe en salle"); repondre("full"); return; }
    v.seances++;
    v.points += donne[i];
    Fiche g;
    const bool ok = hote->memory.write((uintptr_t)a, (const uint8_t *)&v, sizeof v) && fiche(q, &g) && !memcmp(&g.v[i], &v, sizeof v);
    if (ok) avant[q][i] = v;
    snprintf(t, sizeof t, ok ? "fitness : séance de %s comptée (%d sur 3, %d points)" : "fitness : séance de %s refusée (%d, %d)", NOM[i], v.seances, v.points);
    noter(ok ? PENGVIN_LOG_INFO : PENGVIN_LOG_WARN, t);
    repondre(ok ? "counted" : "refused");
}

static bool nombre(const char *json, const char *cle, long *out) {
    const char *p = strstr(json, "\"request\"");
    char *fin;
    if (!p || !(p = strstr(p, cle))) return false;
    p += strlen(cle);
    p += strspn(p, " \t\r\n:");
    *out = strtol(p, &fin, 10);
    return fin != p;
}

static void tick(uintptr_t user, uint32_t frame, double dt, bool joueur_pret) {
    (void)user; (void)frame;
    if (!pret) return;
    if (!joueur_pret) { oublier(); reprise = horloge + 20.0; return; }
    horloge += dt;
    chercher();
    if ((attente += dt) < 0.5) return;
    attente = 0;
    observer();
    char json[2048];
    long id = 0, s = 0, q = 0;
    FILE *f = fopen(demande, "rb");
    if (f) {
        json[fread(json, 1, sizeof json - 1, f)] = 0;
        fclose(f);
        if (strstr(json, "\"request\"") && (!nombre(json, "\"id\"", &id) || !nombre(json, "\"skill\"", &s) || !nombre(json, "\"who\"", &q))) return;
    }
    if (dernier < 0) { dernier = id; return; } /* demande d'une partie précédente */
    if (id != dernier) {
        dernier = id;
        if (s < 0 || s > 1 || q < 0 || q > 1) return;
        en_cours = (int)s; en_cours_qui = (int)q; depuis = horloge;
        reprise = horloge; /* fiche perdue : on la cherche tout de suite */
    }
    if (en_cours >= 0) {
        if (ou[en_cours_qui]) compter(en_cours, en_cours_qui);
        else if (horloge - depuis > 60.0) { en_cours = -1; noter(PENGVIN_LOG_WARN, "fitness : fiche introuvable, séance perdue"); repondre("refused"); }
    }
}

static void preparer(void) {
    const int a = snprintf(demande, sizeof demande, "%.*s/../vise/scripts/.data/animations.json", (int)hote->data_dir.len, (const char *)hote->data_dir.data);
    const int b = snprintf(appris, sizeof appris, "%.*s/fitness.txt", (int)hote->data_dir.len, (const char *)hote->data_dir.data);
    pret = a > 0 && (size_t)a < sizeof demande && b > 0 && (size_t)b < sizeof appris;
    FILE *f = pret ? fopen(appris, "rb") : NULL;
    if (f) {
        if (fscanf(f, "%d %d", &donne[0], &donne[1]) != 2 || donne[0] < 0 || donne[1] < 0) donne[0] = donne[1] = 0;
        fclose(f);
    }
}

__attribute__((visibility("default")))
bool pengvin_mod_entry(const pengvin_host_api_t *h, pengvin_mod_callbacks_t *cb) {
    if (!h || !cb || h->abi_version != PENGVIN_MOD_ABI_VERSION ||
        h->size < offsetof(pengvin_host_api_t, actions_ext)) {
        return false;
    }
    /* Le chemin est placé tel quel dans du JSON : on refuse ce qu'il faudrait échapper. */
    for (size_t i = 0; i < h->mod_dir.len; i++) {
        const uint8_t c = h->mod_dir.data[i];
        if (c < 0x20 || c == '"' || c == '\\') {
            LOG(h, PENGVIN_LOG_ERROR, "chemin du mod non pris en charge");
            return false;
        }
    }
    char json[4096];
    const int n = h->mod_dir.len == 0 || h->mod_dir.len > 4000 ? -1
        : snprintf(json, sizeof json, "{\"dir\":\"%.*s/scripts\"}", (int)h->mod_dir.len,
                   (const char *)h->mod_dir.data);
    if (n <= 0 || (size_t)n >= sizeof json) {
        LOG(h, PENGVIN_LOG_ERROR, "chemin du mod vide ou trop long");
        return false;
    }
    const pengvin_utf8_t message = {(const uint8_t *)json, (size_t)n};
    if (!h->events.emit(h->events.ctx, PENGVIN_UTF8_LIT("vise:register_scripts"), message, 0)) {
        LOG(h, PENGVIN_LOG_ERROR, "VISE n'a pas pu être prévenu : scripts non chargés");
        return false;
    }
    LOG(h, PENGVIN_LOG_INFO, "scripts confiés à VISE");
    hote = h;
    preparer();
    cb->tick = tick;
    return true;
}
