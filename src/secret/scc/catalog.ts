// Catalogue PRIVÉ du Secret Coffee Club : serveur uniquement (API, frontmatter). Ne jamais l'importer depuis un <script> client.
// Les SVG viennent du kit validé (sha256 vérifiés à la copie) ; le test secret-stickers.test.ts contrôle qu'ils restent sans script ni ressource externe.

export const SCC = {
  monQg: 'scc_01_d7631e15eb',
  toujoursLa: 'scc_02_bd69905fff',
  revenant: 'scc_03_2118a24277',
  avantLaVille: 'scc_04_f050a9a83b',
  dernierRayon: 'scc_05_529e21305e',
  zigzag: 'scc_06_ec3fd467e6',
  horsDeMaBulle: 'scc_07_a863fb1fbc',
  coche: 'scc_08_90e563aff0',
  routine: 'scc_09_44418636c2',
  motJuste: 'scc_10_911db7622c',
  dimancheClub: 'scc_11_5be3bd8229',
  pingPong: 'scc_12_1b03c6a7c4',
  doubleEscale: 'scc_13_a289960e0c',
  jackpot: 'scc_14_280a2d80f7',
} as const;
export type SecretId = (typeof SCC)[keyof typeof SCC];

/** Nom dessiné (non traduit) et phrase de révélation, montrés seulement au membre qui détient le sticker. */
export const SECRET_STICKERS: Record<SecretId, { name: string; message: string }> = {
  [SCC.monQg]: { name: 'Mon QG', message: 'Tu connais déjà le comptoir par cœur.' },
  [SCC.toujoursLa]: { name: 'Toujours là', message: 'On commence à te reconnaître !' },
  [SCC.revenant]: { name: 'Le revenant', message: 'Content de te revoir au comptoir.' },
  [SCC.avantLaVille]: { name: 'Avant la ville', message: 'Tu as trouvé ton café avant que la ville ne se réveille.' },
  [SCC.dernierRayon]: { name: 'Dernier rayon', message: 'Une dernière escale avant la fin de la journée.' },
  [SCC.zigzag]: { name: 'Zigzag', message: 'Tu n’aimes pas les chemins tout tracés.' },
  [SCC.horsDeMaBulle]: { name: 'Hors de ma bulle', message: 'Ton passeport ne connaît pas les frontières de ta ville.' },
  [SCC.coche]: { name: 'Coché !', message: 'De ta liste au comptoir, il n’y avait qu’un pas.' },
  [SCC.routine]: { name: 'Routine ? Jamais.', message: 'Toujours une nouvelle adresse !' },
  [SCC.motJuste]: { name: 'Le mot juste', message: 'Merci de partager tes découvertes.' },
  [SCC.dimancheClub]: { name: 'Dimanche Club', message: 'Le dimanche a son petit rituel.' },
  [SCC.pingPong]: { name: 'Ping Pong', message: 'Deux adresses, un rituel qui rebondit.' },
  [SCC.doubleEscale]: { name: 'Double escale', message: 'Deux escales, une journée bien remplie.' },
  [SCC.jackpot]: { name: 'Jackpot !', message: 'Deux surprises d’un coup. Jackpot !' },
};

export const isSecretId = (id: string): id is SecretId => Object.hasOwn(SECRET_STICKERS, id);
