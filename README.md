# MacPulse Pro

MacPulse Pro surveille les ressources de votre Mac dans un tableau de bord flottant, dans la barre des menus et dans un widget de bureau WidgetKit. Il est écrit en Swift et SwiftUI avec les frameworks de macOS. L’app et le widget suivent la langue préférée de macOS, en français ou en anglais.

![Les widgets MacPulse Pro en formats grand, moyen et petit, avec les jauges CPU, RAM et batterie](docs/images/macpulse-widgets.png)

## Utilisation

- Ouvrez `MacPulsePro.app` depuis le Finder. Le tableau de bord et l’indicateur de la barre des menus apparaissent au démarrage.
- Faites glisser la barre de titre pour déplacer la fenêtre. L’icône à droite du titre ouvre la vue détaillée.
- Cliquez sur l’indicateur pour rouvrir le tableau de bord, ouvrir les réglages ou accéder au Moniteur d’activité.
- Dans le menu contextuel du bureau, ouvrez **Modifier les widgets**, sélectionnez **MacPulse Pro**, puis ajoutez un format. Cliquez sur le widget pour revenir au tableau de bord.
- Laissez MacPulse Pro ouvert pour continuer à produire des relevés partagés. Le panneau peut être masqué. Le widget affiche l’heure du dernier relevé et signale les relevés anciens. La mention « Local » indique une mesure effectuée directement par le widget lorsque le relevé partagé est inaccessible.

Le petit format présente le CPU et la RAM. Les formats moyen et grand ajoutent la batterie, le swap, le stockage, les débits disque et réseau, ainsi que des mini-graphiques CPU et RAM. Une mesure manquante apparaît sous la forme d’un tiret. Un swap sans espace alloué a une quantité utilisée, mais le pourcentage reste indéfini.

## Compilation et tests

La compilation a été vérifiée avec Xcode 27.2 et le SDK macOS 27.2 sur un Mac Apple Silicon. La version d’Xcode choisie doit être compatible avec le Mac qui compile. L’app et le widget ciblent macOS 14 ou ultérieur. Le script Release produit un bundle universel arm64 et x86_64.

Une fois le dépôt publié, clonez-le puis lancez le script de compilation. Aucun certificat Apple Developer ni paquet tiers n’est requis pour ce build local. Si Xcode est installé ailleurs, adaptez `DEVELOPER_DIR`.

```sh
git clone https://github.com/hama0benhelel/MacPulse-Pro.git
cd MacPulse-Pro
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
./Utilities/build-local-release.sh
xcodebuild -project MacPulsePro.xcodeproj -scheme MacPulsePro \
  -destination "platform=macOS,arch=$(uname -m)" -derivedDataPath build/DerivedData \
  -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO test
```

Le build local est signé ad hoc et disponible dans `build/Release/MacPulsePro.app`. Copiez ou déplacez l’app complète pour conserver `Contents/PlugIns/MacPulseWidget.appex`. Si macOS refuse l’accès au conteneur partagé avec la signature ad hoc, le widget mesure directement les métriques accessibles. Il conserve jusqu’à 48 points CPU/RAM des six dernières heures dans son propre conteneur. Chaque graphique démarre après deux relevés de la mesure concernée, et les longues interruptions laissent un blanc. La version qui partage les relevés du tableau de bord affiche un historique de cinq minutes.

## Signature Apple du widget

1. Dans Xcode, connectez votre compte à une équipe Apple Developer. Pour un essai local signé, créez ou importez le certificat **Apple Development** de l’équipe dans votre trousseau avec sa clé privée.
2. Dans [Resources/Signing.xcconfig](Resources/Signing.xcconfig), renseignez `DEVELOPMENT_TEAM`, remplacez `CODE_SIGN_IDENTITY = -` par `CODE_SIGN_IDENTITY = Apple Development`, et remplacez `MACPULSE_APP_GROUP` par `VOTRE_TEAM_ID.com.macpulsepro.desktop`. Les deux cibles héritent de ces valeurs. Si vos identifiants d’app diffèrent de ceux du projet, celui de l’extension doit commencer par celui de l’app suivi d’un point. Le style de groupe macOS préfixé par l’équipe ne nécessite pas de profil pour autoriser l’App Group.
3. Archivez le schéma **MacPulsePro** en Release. Pour distribuer à d’autres Mac hors Mac App Store, utilisez l’export Developer ID de l’Organizer avec un certificat **Developer ID Application** et notarisez le bundle complet, extension comprise.
4. Installez le bundle, ouvrez-le une première fois, puis vérifiez la galerie de widgets. Ajoutez les trois formats, vérifiez la présence d’un relevé après lancement de l’app et cliquez sur chaque widget pour rouvrir le panneau.

La compilation et la signature utilisent les outils Apple. Au lancement, le bundle utilise le runtime Swift et les frameworks intégrés à macOS.

Références Apple sur les [App Groups macOS](https://developer.apple.com/documentation/xcode/accessing-app-group-containers) et la [signature de distribution](https://developer.apple.com/documentation/xcode/creating-distribution-signed-code-for-the-mac/).

## Mesures et limites

- Les débits utilisent des différences de compteurs. Leur premier relevé et les reprises après invalidation de la référence peuvent afficher une valeur indisponible.
- La liste des processus inclut les processus lisibles avec les droits de la session. La mémoire par processus correspond à la taille résidente. Les pourcentages de CPU utilisent l’équivalent d’un cœur comme base et peuvent dépasser 100 %.
- Les débits réseau couvrent l’interface principale indiquée par macOS. Les débits disque couvrent les pilotes de stockage bloc qui exposent les compteurs de lecture et d’écriture.
- La RAM utilisée est estimée à partir de la RAM physique, dont on retire les pages libres, le cache de fichiers et les pages purgeables des statistiques Mach. Le tableau de bord affiche la RAM et le swap en Gio (1 Gio = 1 073 741 824 octets). La barre du swap indique la part utilisée de l’espace actuellement alloué à cet usage. La pression mémoire est indisponible jusqu’à la première notification système. Le débit de puissance de la batterie et la consommation de l’ensemble du Mac restent indisponibles. La durée et l’état de charge dépendent des données fournies par macOS.
- Le tableau de bord visible et la fenêtre de la barre des menus utilisent la cadence choisie de 1, 2 ou 5 secondes. Le **mode éco**, activé par défaut, espace les relevés à 10 secondes lorsqu’aucun des deux n’est visible. Il relève aussi la batterie et la capacité de stockage toutes les 10 secondes environ. Sur macOS 15 et versions ultérieures, les tracés de l’historique utilisent les graphiques vectorisés et les processus sont relevés quand leur section est visible.
- L’application tente de sauvegarder un relevé par minute dans le conteneur partagé. WidgetKit choisit l’heure effective du prochain rendu après l’échéance proposée. Voir la [documentation WidgetKit sur les actualisations](https://developer.apple.com/documentation/widgetkit/keeping-a-widget-up-to-date).

Consultez [l’architecture](ARCHITECTURE.md) pour les sources des mesures et le partage avec l’extension.
