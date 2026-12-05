@{
    Id                = 'ADSF-ACL-002'
    Version           = '1.0'
    Name              = 'Droits de réplication des secrets (DCSync) hors Tier 0'
    Category          = 'ACL'
    Severity          = 'Critical'
    Points            = 40
    Description       = 'Une identité hors Tier 0 détient sur la racine du domaine les deux droits DS-Replication-Get-Changes et DS-Replication-Get-Changes-All, directement ou par ses groupes : elle peut obtenir le condensat de tous les mots de passe, krbtgt compris. Les comptes de synchronisation Entra (MSOL_, provAgentgMSA) relèvent de la règle ADSF-HYB-002.'
    References        = @(
        @{ Source = 'ANSSI, points de contrôle Active Directory'; Id = 'vuln_permissions_naming_context'; Title = 'Permissions dangereuses sur la racine des naming contexts (chemins de contrôle)'; Nature = 'PointDeControle'; Level = 1; Url = 'https://cert.cyber.gouv.fr/uploads/ad_checklist.html'; Consulted = '2026-12-05' }
    )
    Mitre             = @('T1003.006')
    Applicability     = @{ MinDomainLevel = $null; Modes = @('Audit') }
    Detection         = @{ Level = 'Directory'; Function = 'Test-ADSFAclReplicationRight' }
    Collections       = @('permissions', 'groups', 'users', 'computers')
    Parameters        = @{}
    Remediation       = @{ Type = 'Manual'; Function = $null; Manual = 'Retirer les droits de réplication de ces identités sur la racine du domaine.' }
    Risks             = 'Un outil qui réplique l''annuaire (synchronisation d''annuaire tiers, audit de mots de passe) cesse de fonctionner.'
    Prerequisites     = 'Identifier l''outil qui utilise ces droits ; journaux de sécurité des DC (événement 4662 avec les GUID de réplication) sur la période d''observation.'
    ExceptionsAllowed = $true
}
