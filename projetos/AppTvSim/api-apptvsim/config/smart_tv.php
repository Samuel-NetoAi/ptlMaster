<?php

return [
    // Additional origins for the stateless OTT routes ONLY. No admin/cookie routes.
    // Example: http://127.0.0.1:5174 . Add "null" only after measuring the LG Origin.
    // An opaque Origin is not device identity: authorization still uses Bearer.
    'allowed_origins' => array_values(array_filter(array_map('trim', explode(',', env('SMART_TV_CORS_ORIGINS', ''))))),
];
