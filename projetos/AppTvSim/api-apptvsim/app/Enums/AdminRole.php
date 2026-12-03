<?php

namespace App\Enums;

/**
 * Fonte única de verdade pros valores de admin_role/role — antes duplicados
 * como arrays soltos em cada validação (#13 da auditoria). Os enums de banco
 * em users.admin_role e admin_invitations.role continuam declarados à parte
 * (limitação do MySQL, que não tem um tipo enum compartilhável entre tabelas).
 */
enum AdminRole: string
{
    case SuperAdmin = 'super_admin';
    case Editor = 'editor';
    case Viewer = 'viewer';
}
