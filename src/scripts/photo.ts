/**
 * Photo réduite avant l'envoi (1 600 px de grand côté, JPEG) : le journal l'affiche en vignette, l'originale de plusieurs Mo
 * n'a pas à quitter le téléphone, ni la position GPS inscrite dedans. null : format illisible ici (HEIC hors Safari), le fichier part tel quel.
 */
export async function shrinkPhoto(file: File): Promise<Blob | null> {
  const img = new Image();
  img.src = URL.createObjectURL(file);
  try {
    await img.decode(); // un <img> respecte l'orientation EXIF, que le canevas reprend
    const k = Math.min(1, 1600 / Math.max(img.naturalWidth, img.naturalHeight));
    const canvas = Object.assign(document.createElement('canvas'), { width: Math.round(img.naturalWidth * k), height: Math.round(img.naturalHeight * k) });
    const ctx = canvas.getContext('2d')!;
    ctx.fillStyle = '#fff'; // un PNG transparent ne devient pas noir en JPEG
    ctx.fillRect(0, 0, canvas.width, canvas.height);
    ctx.drawImage(img, 0, 0, canvas.width, canvas.height);
    const blob = await new Promise<Blob | null>((done) => canvas.toBlob(done, 'image/jpeg', 0.8));
    return blob;
  } catch {
    return null;
  } finally {
    URL.revokeObjectURL(img.src);
  }
}
