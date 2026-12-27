# Mon PEA, app iPhone (version d'essai)

App SwiftUI pour iOS 26, compilee par GitHub Actions (macos-26, Xcode 26), installee avec Sideloadly (compte Apple gratuit, 7 jours).

- Natif, en lecture seule : barre d'onglets, Accueil, Mes Actifs, fiche d'un titre, adresses du NAS.
- Pages web de /work/patrimoine affichees dans l'app (Sources/Web.swift, barre web masquee par CSS) : Watchlist, Patrimoine, Budget, Ajouter, Projection, Gerer mes actifs, synchro Finary. Une seule WKWebView partagee, pour que deux pages ne s'ecrasent pas.
- Sources/Model.swift reprend les calculs de index.html et ne depend que de Foundation. Tests/main.swift affiche ses resultats, a comparer avec la version web.
- project.yml sert a XcodeGen, qui fabrique le projet Xcode. Le fichier installable est l'artefact MonPEA.ipa de chaque compilation.
- Ne jamais mettre de donnees personnelles ni l'adresse Tailscale dans ce depot : elle se saisit dans l'app.
- Pas encore pris en charge : le bouton Exporter de l'onglet Ajouter, les widgets, Face ID.
