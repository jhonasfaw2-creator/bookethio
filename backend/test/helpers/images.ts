import sharp from 'sharp';

/** A real JPEG, like a phone camera's, with EXIF data that must not survive an upload. */
export function cameraJpeg(width = 2400, height = 1800): Promise<Buffer> {
  return sharp({ create: { width, height, channels: 3, background: '#c0784a' } })
    .jpeg()
    .withExif({ IFD0: { Make: 'TestPhone', Artist: 'Selam Tesfaye' } })
    .toBuffer();
}

/** Multipart body with one file, as the app's upload sends it. */
export function photoForm(bytes: Buffer, filename = 'photo.jpg', type = 'image/jpeg'): FormData {
  const form = new FormData();
  form.append('file', new Blob([new Uint8Array(bytes)], { type }), filename);
  return form;
}
