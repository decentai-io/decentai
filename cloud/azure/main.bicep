// DecentAI on Azure: a machine that runs a whole deployment, and workers that add runtimes and sandboxes to it. Once
// it is made, one command on the machine makes the deployment: the outputs say which.

@description('Where people reach DecentAI, such as ai.example.com, which points at the machine\'s address. Empty: the machine\'s own name in Azure, <label>.<region>.cloudapp.azure.com.')
param domain string = ''

@description('The root user\'s email. Let\'s Encrypt is given it too, for the domain\'s certificate.')
param email string

@description('Your SSH public key, for the machines\' user.')
param sshPublicKey string

@description('Where SSH may come from: an address range, such as 203.0.113.0/24, or * for anywhere.')
param sshSource string

@description('The machines\' user, which SSH reaches.')
param adminUsername string = 'azureuser'

@description('The machine\'s own name in Azure is <label>.<region>.cloudapp.azure.com.')
@minLength(3)
@maxLength(63)
param label string = 'decentai-${uniqueString(resourceGroup().id)}'

@description('Where the machines run.')
param location string = resourceGroup().location

@description('The start of every name here, and of the secrets in the vault.')
@minLength(1)
@maxLength(20)
param name string = 'decentai'

@description('The version installed when the machines are made. A machine is upgraded on itself later, with install.sh and `decentai upgrade`.')
param decentaiVersion string = '1.0.4'

@description('The machine runs every kind of node: 8 GB of memory at least. The p sizes are ARM (Cobalt, Ampere).')
@allowed([
  'Standard_D2as_v5', 'Standard_D4as_v5', 'Standard_D8as_v5', 'Standard_D2as_v6', 'Standard_D4as_v6', 'Standard_D8as_v6'
  'Standard_D2s_v5', 'Standard_D4s_v5', 'Standard_D8s_v5', 'Standard_B2ms', 'Standard_B4ms'
  'Standard_D2ps_v5', 'Standard_D4ps_v5', 'Standard_D8ps_v5', 'Standard_D2ps_v6', 'Standard_D4ps_v6', 'Standard_D8ps_v6'
])
param machineSize string = 'Standard_D2as_v5'

@description('The machine\'s disk, in GB, which holds the database and every node\'s data.')
@minValue(30)
@maxValue(2048)
param diskSize int = 40

@description('Machines that add runtimes and sandboxes. Without a licence a deployment runs one node of each kind, which the machine runs already: a worker\'s nodes are kept out until a licence lets them in.')
@minValue(0)
@maxValue(100)
param workers int = 0

@description('Each worker\'s size. The p sizes are ARM.')
@allowed([
  'Standard_D2as_v5', 'Standard_D4as_v5', 'Standard_D8as_v5', 'Standard_D2as_v6', 'Standard_D4as_v6', 'Standard_D8as_v6'
  'Standard_D2s_v5', 'Standard_D4s_v5', 'Standard_D8s_v5', 'Standard_B2ms', 'Standard_B4ms'
  'Standard_D2ps_v5', 'Standard_D4ps_v5', 'Standard_D8ps_v5', 'Standard_D2ps_v6', 'Standard_D4ps_v6', 'Standard_D8ps_v6'
])
param workerSize string = 'Standard_D2as_v5'

@description('The nodes each worker runs.')
@allowed(['runtime sandbox', 'sandbox', 'runtime'])
param workerKinds string = 'runtime sandbox'

var armSizes = [
  'Standard_D2ps_v5', 'Standard_D4ps_v5', 'Standard_D8ps_v5', 'Standard_D2ps_v6', 'Standard_D4ps_v6', 'Standard_D8ps_v6'
]
var ubuntu = {
  publisher: 'Canonical'
  offer: 'ubuntu-24_04-lts'
  version: 'latest'
}
var fqdn = '${label}.${location}.cloudapp.azure.com'
var site = empty(domain) ? fqdn : domain
// Key Vault's names are the world's: 3 to 24 letters, digits and dashes.
var vaultName = 'dai${uniqueString(resourceGroup().id, name)}'
var store = 'azure:${vaultName}/${name}'
// Azure's own roles: Key Vault Secrets Officer writes a vault's secrets, Key Vault Secrets User reads them.
var secretsOfficer = subscriptionResourceId('Microsoft.Authorization/roleDefinitions', 'b86a8fe4-44ce-4948-aee5-eccb2c155cd7')
var secretsUser = subscriptionResourceId('Microsoft.Authorization/roleDefinitions', '4633458b-17de-408a-b874-0445c86b69e6')
var ssh = {
  disablePasswordAuthentication: true
  ssh: {publicKeys: [{path: '/home/${adminUsername}/.ssh/authorized_keys', keyData: sshPublicKey}]}
}

func filled(script string, version string, store string, kinds string, site string, email string) string =>
  replace(replace(replace(replace(replace(script, '@VERSION@', version), '@STORE@', store), '@KINDS@', kinds),
    '@DOMAIN@', site), '@EMAIL@', email)

// What the machine runs once, when it is made: the script in its user data. Azure refuses any change to a machine's
// custom data once it is made, and lets its user data change: so a later deployment of this file, with another version
// or a newer script, still succeeds. This never changes.
var fromUserData = '''#!/bin/sh
set -eu
curl -fsS --retry 10 --retry-delay 3 --retry-connrefused -H Metadata:true \
  'http://169.254.169.254/metadata/instance/compute/userData?api-version=2021-01-01&format=text' |
  base64 -d > /run/decentai-machine.sh
exec sh /run/decentai-machine.sh
'''

// ── The network: one subnet, from which alone the vault is reached ───────────────────────────────────────────────

resource network 'Microsoft.Network/virtualNetworks@2024-05-01' = {
  name: name
  location: location
  properties: {
    addressSpace: {addressPrefixes: ['10.80.0.0/16']}
    subnets: [
      {
        name: 'machines'
        properties: {
          addressPrefix: '10.80.0.0/24'
          serviceEndpoints: [{service: 'Microsoft.KeyVault'}]
        }
      }
    ]
  }
}

// ── The firewall: people reach the machine's edge, SSH comes from where you say, and the machines reach each other's
//    nodes (Azure's own rule AllowVnetInBound) ──────────────────────────────────────────────────────────────────────

resource machineRules 'Microsoft.Network/networkSecurityGroups@2024-05-01' = {
  name: '${name}-machine'
  location: location
  properties: {
    securityRules: [
      {
        name: 'https'
        properties: {
          priority: 100, direction: 'Inbound', access: 'Allow', protocol: 'Tcp'
          sourceAddressPrefix: 'Internet', sourcePortRange: '*', destinationAddressPrefix: '*', destinationPortRange: '443'
        }
      }
      {
        name: 'http'
        properties: {
          priority: 110, direction: 'Inbound', access: 'Allow', protocol: 'Tcp'
          sourceAddressPrefix: 'Internet', sourcePortRange: '*', destinationAddressPrefix: '*', destinationPortRange: '80'
        }
      }
      {
        name: 'ssh'
        properties: {
          priority: 120, direction: 'Inbound', access: 'Allow', protocol: 'Tcp'
          sourceAddressPrefix: sshSource, sourcePortRange: '*', destinationAddressPrefix: '*', destinationPortRange: '22'
        }
      }
    ]
  }
}

resource workerRules 'Microsoft.Network/networkSecurityGroups@2024-05-01' = {
  name: '${name}-worker'
  location: location
  properties: {
    securityRules: [
      {
        name: 'ssh'
        properties: {
          priority: 120, direction: 'Inbound', access: 'Allow', protocol: 'Tcp'
          sourceAddressPrefix: sshSource, sourcePortRange: '*', destinationAddressPrefix: '*', destinationPortRange: '22'
        }
      }
    ]
  }
}

// ── The store: a vault that the machine writes and the workers read, each with its own identity ───────────────────

resource vault 'Microsoft.KeyVault/vaults@2023-07-01' = {
  name: vaultName
  location: location
  properties: {
    tenantId: subscription().tenantId
    sku: {family: 'A', name: 'standard'}
    enableRbacAuthorization: true
    softDeleteRetentionInDays: 7
    networkAcls: {
      defaultAction: 'Deny'
      bypass: 'None'
      virtualNetworkRules: [{id: network.properties.subnets[0].id}]
    }
  }
}

// ── The machine: every kind of node, once `decentai install` is run on it ───────────────────────────────────────

resource address 'Microsoft.Network/publicIPAddresses@2024-05-01' = {
  name: '${name}-machine'
  location: location
  sku: {name: 'Standard'}
  properties: {
    publicIPAllocationMethod: 'Static'
    dnsSettings: {domainNameLabel: label}
  }
}

resource machineCard 'Microsoft.Network/networkInterfaces@2024-05-01' = {
  name: '${name}-machine'
  location: location
  properties: {
    networkSecurityGroup: {id: machineRules.id}
    ipConfigurations: [
      {
        name: 'machine'
        properties: {
          subnet: {id: network.properties.subnets[0].id}
          privateIPAllocationMethod: 'Dynamic'
          publicIPAddress: {id: address.id}
        }
      }
    ]
  }
}

resource machine 'Microsoft.Compute/virtualMachines@2024-07-01' = {
  name: '${name}-machine'
  location: location
  identity: {type: 'SystemAssigned'}
  properties: {
    hardwareProfile: {vmSize: machineSize}
    osProfile: {
      computerName: name
      adminUsername: adminUsername
      linuxConfiguration: ssh
      customData: base64(fromUserData)
    }
    userData: base64(filled(loadTextContent('machine.sh'), decentaiVersion, store, workerKinds, site, email))
    storageProfile: {
      imageReference: union(ubuntu, {sku: contains(armSizes, machineSize) ? 'server-arm64' : 'server'})
      osDisk: {
        createOption: 'FromImage'
        diskSizeGB: diskSize
        managedDisk: {storageAccountType: 'Premium_LRS'}
        deleteOption: 'Delete'
      }
    }
    networkProfile: {networkInterfaces: [{id: machineCard.id, properties: {deleteOption: 'Delete'}}]}
  }
}

resource machineWrites 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(vault.id, machine.id, secretsOfficer)
  scope: vault
  properties: {roleDefinitionId: secretsOfficer, principalId: machine.identity.principalId, principalType: 'ServicePrincipal'}
}

// ── Workers: runtimes and sandboxes, which start from the store ──────────────────────────────────────────────────

resource workerSet 'Microsoft.Compute/virtualMachineScaleSets@2024-07-01' = {
  name: '${name}-workers'
  location: location
  identity: {type: 'SystemAssigned'}
  sku: {name: workerSize, capacity: workers}
  properties: {
    orchestrationMode: 'Uniform'
    upgradePolicy: {mode: 'Manual'}
    overprovision: false
    virtualMachineProfile: {
      osProfile: {
        computerNamePrefix: 'worker'
        adminUsername: adminUsername
        linuxConfiguration: ssh
        customData: base64(filled(loadTextContent('worker.sh'), decentaiVersion, store, workerKinds, site, email))
      }
      storageProfile: {
        imageReference: union(ubuntu, {sku: contains(armSizes, workerSize) ? 'server-arm64' : 'server'})
        osDisk: {createOption: 'FromImage', diskSizeGB: 30, managedDisk: {storageAccountType: 'Premium_LRS'}}
      }
      networkProfile: {
        networkInterfaceConfigurations: [
          {
            name: 'worker'
            properties: {
              primary: true
              networkSecurityGroup: {id: workerRules.id}
              ipConfigurations: [
                {
                  name: 'worker'
                  properties: {
                    subnet: {id: network.properties.subnets[0].id}
                    // An address of its own, for what it fetches: a new network has no way out without one.
                    publicIPAddressConfiguration: {name: 'worker', sku: {name: 'Standard'}, properties: {idleTimeoutInMinutes: 15}}
                  }
                }
              ]
            }
          }
        ]
      }
    }
  }
}

resource workersRead 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(vault.id, workerSet.id, secretsUser)
  scope: vault
  properties: {roleDefinitionId: secretsUser, principalId: workerSet.identity.principalId, principalType: 'ServicePrincipal'}
}

@description('Where people reach DecentAI, once the deployment is made')
output address string = 'https://${site}'

@description('The machine\'s public address')
output machineIp string = address.properties.ipAddress

@description('What your DNS holds, before the deployment is made')
output pointTheDomain string = empty(domain) ? 'Nothing: ${fqdn} is the machine\'s own name in Azure' : 'An A record: ${domain} pointing at ${address.properties.ipAddress}'

@description('A shell on the machine')
output connect string = 'ssh ${adminUsername}@${fqdn}'

@description('On the machine, a few minutes after it is made: makes the deployment, gives the root user\'s code, and hands you the roots\' private keys, encrypted under a passphrase you type')
output makeTheDeployment string = 'cd ~ && sudo decentai install --domain ${site} --email ${email}'

@description('Where the workers start from, filled by the machine once the deployment is made')
output store string = store
