# Dérogations ADSecFramework - EXEMPLE
# Une dérogation retire un constat du score sans le masquer : il reste visible dans les
# rapports avec la mention « dérogation ». Chaque dérogation a un périmètre précis, un
# propriétaire côté client, un approbateur et une date d'expiration (12 mois au plus).
# Validation : Test-ADSFConfiguration -Path .\Exceptions.Example.psd1 -Kind Exceptions
@{
    SchemaVersion = '1.0'
    Exceptions    = @(
        @{
            RuleId        = 'ADSF-KRB-004'
            Scope         = 'CN=svc-erp,OU=Comptes de service,DC=corp,DC=exemple,DC=fr'
            Justification = 'Application ERP v8 incompatible AES ; migration vers la v9 planifiée au T2 2027 (projet ERP-2027).'
            Owner         = 'Responsable applicatif ERP'
            ApprovedBy    = 'RSSI ClientA'
            ExpiresOn     = '2027-06-30'
        }
    )
}
