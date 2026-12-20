<?php
require_once __DIR__ . '/config.php';

$token = current_token();
if ($token) {
    api_request('POST', '/logout', null, $token);
}

session_unset();
session_destroy();
header('Location: /index.php');
exit;

