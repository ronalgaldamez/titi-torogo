<footer class="tl-footer">
    <div class="tl-wrap">
        <div>
            <div class="tl-logo">toro<span>go</span><b>.</b></div>
            <p>{{ $content['footer_description'] }} {{ $content['footer_location'] }}</p>
        </div>
        <nav aria-label="Información">
            <a href="mailto:{{ $content['contact_email'] }}">Ayuda</a>
            <a href="{{ route('landing.legal', 'terminos') }}">Términos</a>
            <a href="{{ route('landing.legal', 'privacidad') }}">Privacidad</a>
            <a href="{{ route('landing.legal', 'cookies') }}">Cookies</a>
            <a href="{{ route('landing.legal', 'eliminar-cuenta') }}">Eliminar mi cuenta</a>
        </nav>
        <small>© {{ now()->year }} ToroGo · {{ $content['footer_credit'] }}</small>
    </div>
</footer>
