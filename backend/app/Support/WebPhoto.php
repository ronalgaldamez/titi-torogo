<?php

namespace App\Support;

class WebPhoto
{
    /** Achica la foto a ese ancho y la pasa a WebP. Devuelve null si no se puede leer. */
    public static function shrink(string $bytes, int $width): ?string
    {
        $photo = @imagecreatefromstring($bytes);
        if ($photo === false) {
            return null;
        }
        imagepalettetotruecolor($photo);

        // El celular guarda la foto acostada y anota cómo girarla; WebP pierde esa nota.
        $file = fopen('php://temp', 'r+b');
        fwrite($file, $bytes);
        rewind($file);
        $angle = [3 => 180, 6 => -90, 8 => 90][@exif_read_data($file)['Orientation'] ?? 1] ?? 0;
        fclose($file);
        if ($angle !== 0) {
            $photo = imagerotate($photo, $angle, 0);
        }
        if (imagesx($photo) > $width) {
            $photo = imagescale($photo, $width);
        }
        imagesavealpha($photo, true);

        ob_start();
        $saved = imagewebp($photo, null, 78);
        $webp = ob_get_clean();

        return $saved && $webp !== '' ? $webp : null;
    }
}
