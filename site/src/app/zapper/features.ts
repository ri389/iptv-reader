export interface Feature {
  id: string;
  name: string;
  text: string;
  /** What the screenshot shows, for people who cannot see it. */
  alt: string;
}

/** Shown as a channel list: the order is the channel number. */
export const features: Feature[] = [
  {
    id: 'accueil',
    name: 'Accueil',
    text: 'Les films et épisodes en cours reprennent là où vous vous êtes arrêté. Vos dernières chaînes sont juste en dessous.',
    alt: 'Page d’accueil de l’application, avec les films à reprendre et les dernières chaînes regardées',
  },
  {
    id: 'direct',
    name: 'Direct',
    text: 'La chaîne se lance à côté de la liste. Vous voyez le programme en cours et le suivant avant de zapper.',
    alt: 'Une chaîne en lecture à côté de la liste des chaînes et de leurs programmes',
  },
  {
    id: 'multi',
    name: 'Quatre écrans',
    text: 'Deux, trois ou quatre chaînes en même temps. Cliquez sur une image pour entendre son commentaire.',
    alt: 'Quatre chaînes affichées en même temps dans une grille',
  },
  {
    id: 'films',
    name: 'Films et séries',
    text: 'Affiche, résumé, durée et note sur une même fiche. L’épisode suivant démarre tout seul.',
    alt: 'Fiche d’un film avec son affiche, son résumé et le bouton de lecture',
  },
  {
    id: 'recherche',
    name: 'Recherche',
    text: 'Un seul champ cherche dans les chaînes, les films et les séries, même quand il y en a des milliers.',
    alt: 'Résultats de recherche regroupant des chaînes, des films et des séries',
  },
  {
    id: 'appareils',
    name: 'Téléphone et PC',
    text: 'Scannez le code affiché sur le PC avec le téléphone. Comptes, favoris et reprises passent de l’un à l’autre sur votre Wi-Fi.',
    alt: 'Le PC affiche un QR code à scanner avec le téléphone',
  },
];
