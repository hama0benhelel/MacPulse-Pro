# Architecture de MacPulse Pro

`App/` héberge l’interface SwiftUI et le panneau AppKit. Le panneau utilise un état de fenêtre mémorisé. L’URL `macpulsepro://dashboard` dirige les clics du widget vers ce panneau. La scène `MenuBarExtra` garde les commandes accessibles lorsque le panneau est masqué.

`ViewModels/` publie les relevés vers l’interface sur l’acteur principal et persiste les réglages dans UserDefaults. La collecte elle-même s’exécute sur l’acteur `MonitorService`. À la sortie de veille, l’application invalide les références des compteurs pour ne pas attribuer le temps de veille à un débit récent.

## Collecte

| Mesure | Source |
| --- | --- |
| CPU | Mach `host_processor_info`, différences de ticks par cœur et agrégat pondéré |
| RAM | Mach `host_statistics64`, taille de page, mémoire physique et notifications Dispatch de pression |
| Swap | MIB système `vm.swapusage` |
| Batterie | Instantané `IOPowerSources` |
| Capacité | Clés de capacité de l’URL du volume de données |
| Activité disque | Compteurs des pilotes de périphériques bloc via IOKit |
| Réseau | System Configuration pour l’interface principale et les adresses. Compteurs de l’interface via le MIB de routage. |
| Processus | `libproc` pour les temps CPU, les PID, les dates de démarrage et la taille résidente. AppKit pour les icônes. |

Les compteurs cumulatifs sont différenciés avec le temps monotone. Un compteur décroissant, un changement de source, un délai trop long ou une référence absente invalide le débit sur cet intervalle. L’historique conserve jusqu’à 302 points en mémoire et les graphiques affichent une fenêtre de 60 secondes ou 5 minutes. Les notifications sont optionnelles, avec un délai de 30 secondes pour le CPU et un délai de répétition de 30 minutes par alerte.

## Extension WidgetKit

Les cibles partagent les modèles Codable, les composants de présentation et la valeur `MACPULSE_APP_GROUP`. L’application résout le conteneur avec FileManager et écrit atomiquement `monitoring-v1.json`. L’instantané contient les dernières valeurs mesurées, leur date et des points d’historique échantillonnés. Les détails des processus et les adresses IP restent dans l’application.

`Widget/` contient le fournisseur de chronologie et les vues par famille. Le fournisseur utilise le fichier partagé en priorité. Si aucun instantané partagé n’est lisible, il utilise les sondes communes pour recueillir un relevé dans son propre processus. Il persiste atomiquement le dernier instantané et jusqu’à 48 points CPU/RAM des six dernières heures dans le dossier Application Support du widget. Les demandes proches partagent le dernier relevé pendant une minute. Un verrou coordonne aussi les écritures entre processus. Le widget affiche les points mesurés et interrompt le trait quand deux valeurs sont séparées par plus d’une heure.

L’app demande un rechargement à sa première tentative de publication. WidgetKit pilote ensuite la cadence, avec une échéance proposée de 20 minutes si un relevé est disponible ou de 30 minutes en son absence. Le widget signale un relevé ancien après une heure. La conservation de l’historique local réutilise les mesures de ces actualisations.

Les métriques sont collectées et stockées localement. Le projet n’ajoute ni paquet tiers ni télémétrie. La cible du widget est sandboxée. L’application utilise les droits de l’utilisateur connecté pour la lecture des statistiques système et des processus.
