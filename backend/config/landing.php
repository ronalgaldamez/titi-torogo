<?php

// Cada texto: clave => [nombre en el panel, valor inicial]. Al cambiar un valor
// inicial, usar una clave nueva: el panel guarda todos los textos y el viejo gana.
return [
    'sections' => [
        'Buscadores' => [
            'meta_title' => ['Título de la página', 'ToroGo · Lo bueno está cerca'],
            'meta_description' => ['Descripción para buscadores', 'Conocé ToroGo, restaurantes locales y entregas en zonas de Tejutla, Chalatenango.'],
        ],
        'Portada' => [
            'hero_title' => ['Título (podés usar saltos de línea)', 'Lo bueno está cerca.'],
            'hero_accent' => ['Segunda línea', 'Y te lo llevamos.'],
            'hero_description' => ['Descripción', 'Conectamos los sabores de tu zona con las ganas de quedarte en casa. Eso es ToroGo.'],
            'hero_image_alt' => ['Descripción accesible de la foto de portada', 'Pupusas calientes con curtido y salsa'],
        ],
        'Cómo funciona' => [
            'how_heading' => ['Título', 'Tres pasos y a comer'],
            'step_1_name' => ['Paso 1: título', 'Decinos dónde'],
            'step_1_text' => ['Paso 1: descripción', 'Usá tu ubicación o marcala en el mapa.'],
            'step_2_name' => ['Paso 2: título', 'Elegí lo tuyo'],
            'step_2_text' => ['Paso 2: descripción', 'Ves el total con envío antes de confirmar.'],
            'step_3_name' => ['Paso 3: título', 'Pagá al recibir'],
            'step_3_text' => ['Paso 3: descripción', 'En efectivo, cuando tengas tu comida.'],
        ],
        'Somos ToroGo' => [
            'story_title' => ['Título', 'De la cocina de tu vecino'],
            'story_accent' => ['Segunda parte del título', 'A tu mesa.'],
            'story_text' => ['Descripción', 'Comedores, pupuserías y tiendas de aquí. Cada pedido se queda en tu comunidad.'],
            'story_image_alt' => ['Descripción accesible de la foto de historia', 'Imagen ilustrativa de manos preparando un sándwich en una cocina local'],
        ],
        'Sumate' => [
            'restaurant_question' => ['Restaurantes: título', '¿Tenés un negocio?'],
            'restaurant_description' => ['Restaurantes: descripción', 'Mostrá tu menú, recibí pedidos y llegá a más personas de tu zona.'],
            'restaurant_button' => ['Restaurantes: botón', 'Quiero sumar mi negocio'],
            'courier_question' => ['Motoristas: título', '¿Tenés moto?'],
            'courier_description' => ['Motoristas: descripción', 'Formá parte de las entregas que conectan a nuestra comunidad.'],
            'courier_button' => ['Motoristas: botón', 'Quiero repartir con ToroGo'],
        ],
        'Preguntas frecuentes' => [
            'faq_app_question' => ['Pregunta 1', '¿Necesito descargar la app?'],
            'faq_app_answer' => ['Respuesta 1', 'No. Podés pedir y seguir tu entrega desde esta página, en la compu o en el teléfono.'],
            'faq_2_question' => ['Pregunta 2', '¿Dónde entregan?'],
            'faq_2_answer' => ['Respuesta 2', 'Empezamos en zonas de Tejutla, Chalatenango. La cobertura y los restaurantes disponibles dependen de tu ubicación.'],
            'faq_3_question' => ['Pregunta 3', '¿Cómo pago mi pedido?'],
            'faq_3_answer' => ['Respuesta 3', 'En efectivo al recibir. Antes de confirmar verás el total de los productos y el costo de envío.'],
            'faq_4_question' => ['Pregunta 4', '¿Puedo ver por dónde viene?'],
            'faq_4_answer' => ['Respuesta 4', 'Sí. Durante la entrega podrás consultar el seguimiento de tu pedido y la ubicación compartida por el motorista asignado.'],
        ],
        'Cierre y contacto' => [
            'stores_note' => ['Nota sobre la app', 'Próximamente en Google Play. En iPhone, pedí desde esta página.'],
            'footer_description' => ['Frase bajo la marca', 'Hecho para estar cerca.'],
            'footer_location' => ['Ubicación del pie de página', 'Chalatenango, El Salvador.'],
            'footer_credit' => ['Crédito de desarrollo', 'Desarrollado por Yerba Digital'],
            'contact_email' => ['Correo de contacto (vacío usa el correo predeterminado de ToroGo)', 'torogoappsv@gmail.com'],
        ],
    ],
    'images' => [
        'hero' => ['label' => 'Foto de portada', 'default' => 'images/landing/pupusas-banner.webp'],
        'story' => ['label' => 'Foto de la historia: cocina local', 'default' => 'images/landing/cocina-local.webp'],
    ],
];
