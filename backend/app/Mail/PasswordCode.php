<?php

namespace App\Mail;

use Illuminate\Mail\Mailable;
use Illuminate\Mail\Mailables\Content;
use Illuminate\Mail\Mailables\Envelope;

/** El código de 6 números para recuperar la contraseña. */
class PasswordCode extends Mailable
{
    public function __construct(public string $code, public int $minutes) {}

    public function envelope(): Envelope
    {
        return new Envelope(subject: 'Tu código para entrar a ToroGo');
    }

    public function content(): Content
    {
        return new Content(view: 'mail.password-code', text: 'mail.password-code-text');
    }
}
