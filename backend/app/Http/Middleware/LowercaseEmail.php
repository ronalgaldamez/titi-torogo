<?php

namespace App\Http\Middleware;

use Illuminate\Foundation\Http\Middleware\TransformsRequest;
use Illuminate\Support\Str;

/** «Ana@gmail.com» y «ana@gmail.com» son la misma cuenta, en la API y en el panel. */
class LowercaseEmail extends TransformsRequest
{
    protected function transform($key, $value)
    {
        return $key === 'email' && is_string($value) ? Str::lower($value) : $value;
    }
}
