import { Component } from '@angular/core';

@Component({
  selector: 'app-questions',
  templateUrl: './questions.html',
})
export class Questions {
  protected readonly items = [
    {
      q: 'Est-ce que l’application contient des chaînes ?',
      a: 'Non. IPTV Reader est un lecteur : il ne fournit, ne vend et n’héberge aucune chaîne, aucun film et aucun abonnement. Il faut déjà avoir un compte Xtream Codes ou un lien M3U, et vous assurer que cette source est légale.',
    },
    {
      q: 'Qu’est-ce qu’il me faut pour me connecter ?',
      a: 'Soit l’adresse du serveur, l’identifiant et le mot de passe donnés par votre fournisseur, soit un lien M3U.',
    },
    {
      q: 'Où sont gardés mes identifiants ?',
      a: 'Sur votre appareil, chiffrés. L’application n’a pas de serveur à elle : elle parle seulement à celui de votre fournisseur. Si vous liez votre téléphone et votre PC, ils échangent directement sur votre réseau local.',
    },
    {
      q: 'Puis-je vraiment regarder quatre chaînes à la fois ?',
      a: 'Oui, si votre abonnement l’accepte. Beaucoup n’autorisent qu’une ou deux lectures en même temps : l’application vous prévient avant de dépasser la limite annoncée.',
    },
    {
      q: 'Est-ce que ça marche sur Android TV ?',
      a: 'L’application a une interface pour télécommande, mais elle n’a pas encore été essayée sur une vraie télé. Pour un boîtier en 32 bits, prenez la version 32 bits.',
    },
    {
      q: 'Comment faire une mise à jour ?',
      a: 'Téléchargez la nouvelle version ici et installez-la par-dessus l’ancienne. Vos comptes, favoris et reprises sont conservés.',
    },
  ];
}
