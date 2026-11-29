require 'fileutils'
require 'json'
require 'open3'
require 'tmpdir'

$stdout.sync = true

# Run outside the build sandbox: Nix evaluates the installed provider flakes
# through the daemon, using locked test inputs and disposable configuration.
def check_projection_contract(provider:, nixpkgs:, vpsadmin:)
  expression = <<~'NIX'
    let
      nixpkgs = builtins.getFlake (builtins.getEnv "PROJECTION_NIXPKGS");
      vpsadmin = { outPath = builtins.getEnv "PROJECTION_VPSADMIN"; };
      provider = import (builtins.getEnv "PROJECTION_PROVIDER" + "/flake.nix");
      project = (provider.outputs { self = { }; inherit nixpkgs;
        vpsadmin = { }; vpsadminos = { }; vpsadminWebui = { }; vpsfStatus = { };
      }).lib.projectUpdateConfig;
      machine = spin: {
        inherit spin;
        qemu = "/nix/store/old-qemu"; virtiofsd = "/nix/store/old-virtiofsd";
        sharedFileSystems = { vpsadminos = "/boot/source"; vpsadmin = "/same/source"; };
        memory = 4096; cpus = 4; disks = [ ]; networks = [ ]; kernelParams = [ ];
        kernel = "/old/kernel"; initrd = "/old/initrd"; toplevel = "/old/system";
      };
      old = { machines = {
        services = (machine "nixos") // { rootDisk = { device = "root.img"; image = "/old/image"; }; };
        node1 = (machine "vpsadminos") // { squashfs = "/old/squashfs"; };
      }; labels = { old = true; }; };
      next = old // { machines = builtins.mapAttrs (name: m: m // {
        qemu = "/nix/store/new-qemu"; virtiofsd = "/nix/store/new-virtiofsd";
        sharedFileSystems = m.sharedFileSystems // { vpsadminos = "/selected/source"; };
        kernel = "/new/kernel"; initrd = "/new/initrd"; toplevel = "/new/system";
      } // (if name == "services" then { rootDisk = m.rootDisk // { image = "/new/image"; }; }
      else { squashfs = "/new/squashfs"; })) old.machines; labels.selectedRevision = "new"; };
      lazy = next // { machines = next.machines // { node1 = next.machines.node1 // {
        toplevel = throw "unrelated node system forced"; kernel = throw "unrelated node kernel forced";
        initrd = throw "unrelated node initrd forced"; squashfs = throw "unrelated node squashfs forced";
      }; }; };
      services = project old "services" lazy;
      node = project old "node1" next;
      all = project old "all" next;
      boot = project old "boot" lazy;
      withoutImage = old // { machines = old.machines // { services = old.machines.services // {
        rootDisk = builtins.removeAttrs old.machines.services.rootDisk [ "image" ];
      }; }; };
      absentImage = project withoutImage "services" next;
      withConfig = old // { machines = builtins.mapAttrs (_: m: m // {
        sharedFileSystems = m.sharedFileSystems // { config = "/recorded/configuration"; };
      }) old.machines; };
      configRemoved = !(builtins.tryEval (builtins.deepSeq (project withConfig "services" next) true)).success;
      mutations = [
        (m: m // { memory = 8192; }) (m: m // { cpus = 8; })
        (m: m // { disks = [ { device = "another.img"; } ]; })
        (m: m // { networks = [ { type = "user"; } ]; })
        (m: m // { sharedFileSystems = m.sharedFileSystems // { vpsadmin = "/different"; }; })
        (m: m // { sharedFileSystems = m.sharedFileSystems // { config = "/new/configuration"; }; })
        (m: m // { sharedFileSystems = builtins.removeAttrs m.sharedFileSystems [ "vpsadminos" ]; })
        (m: m // { bootMode = "firmware"; }) (m: m // { kernelParams = [ "changed" ]; })
        (m: m // { rootDisk = m.rootDisk // { device = "other.img"; }; })
      ];
      refused = change: !(builtins.tryEval (builtins.deepSeq (project old "services" (next // {
        machines = next.machines // { services = change next.machines.services; };
      })) true)).success;
      testModule = import (builtins.getEnv "PROJECTION_PROVIDER" + "/nix/test.nix");
      selectedWebui = {
        nixosModules.default = { };
        packages.x86_64-linux = { frontend = "/selected/webui/frontend"; bff = "/selected/webui/bff"; };
      };
      fixtureFrom = testModule: configSourcePath: clusterConfigFile: (testModule (
        builtins.mapAttrs (_: _: "") (builtins.functionArgs testModule) // {
          lib = nixpkgs.lib; inherit vpsadmin; vpsadminWebui = selectedWebui;
          topology = "single"; networkMode = "bridge"; workspace = "/fixture"; slug = "config-export";
          inherit configSourcePath clusterConfigFile;
          webuiCredentialsDir = "/private/host-credentials";
          vpsadminWebuiRevision = "1111111111111111111111111111111111111111";
          vpsadminWebuiRevisionDirty = "0"; vpsadminWebuiSourceKind = "worktree";
        }
      )) { pkgs = {
        ruby = "/pinned/ruby";
        writeShellScriptBin = name: script: "/nix/store/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa-${name}";
      }; };
      fixture = fixtureFrom testModule;
      enabledFixture = fixtureFrom (import (builtins.getEnv "PROJECTION_ENABLED_PROVIDER" + "/nix/test.nix"));
      enabled = enabledFixture "" "";
      disabled = enabledFixture "" (builtins.getEnv "PROJECTION_WEBUI_DISABLED");
      servicesConfig = test: (builtins.elemAt test.machines.services.config.imports 1) {
        config = { }; lib = nixpkgs.lib;
        pkgs = { coreutils = "/pinned/coreutils"; stdenv.hostPlatform.system = "x86_64-linux"; };
      };
      enabledServices = servicesConfig enabled;
      disabledServices = servicesConfig disabled;
      webui = enabledServices.containers.newadmin.content.config.services.vpsadmin-webui;
      domain = (builtins.fromJSON (builtins.readFile (builtins.getEnv "PROJECTION_ENABLED_PROVIDER" + "/default-config.json"))).domains.newadmin;
      noConfig = fixture "" "";
      config = fixture "/selected/configuration" "";
      mounted = fixture "" (builtins.getEnv "PROJECTION_WEBUI_MOUNT");
      ssh = fixture "" (builtins.getEnv "PROJECTION_WEBUI_SSH");
      invalid = fixture "" (builtins.getEnv "PROJECTION_WEBUI_INVALID");
      guestMounts = test: {
        services = ((builtins.elemAt test.machines.services.config.imports 1) {
          config = { }; pkgs = { }; lib = nixpkgs.lib;
        }).fileSystems;
        node1 = ((builtins.elemAt test.machines.node1.config.imports 2) {
          pkgs = { }; lib = nixpkgs.lib;
        }).fileSystems;
      };
      sshServices = (builtins.elemAt ssh.machines.services.config.imports 1) {
        config = { }; pkgs.coreutils = "/pinned/coreutils"; lib = nixpkgs.lib;
      };
      retainedSsh = project old "services" (next // { labels = ssh.labels; });
      # An older mounted-only projection adds a share to this SSH/disabled
      # layout. Both the old and new strict layout contracts reject it.
      oldMountedProjection = next // { machines = next.machines // {
        services = next.machines.services // { sharedFileSystems =
          next.machines.services.sharedFileSystems // {
            webuiCredentials = mounted.machines.services.sharedFileSystems.webuiCredentials;
          };
        };
      }; };
    in
    assert services.machines.node1 == old.machines.node1;
    assert services.machines.services.toplevel == "/new/system";
    assert services.machines.services.kernel == "/new/kernel";
    assert services.machines.services.rootDisk.image == "/old/image";
    assert services.machines.services.qemu == old.machines.services.qemu;
    assert services.machines.services.virtiofsd == old.machines.services.virtiofsd;
    assert services.machines.services.sharedFileSystems.vpsadminos == "/boot/source";
    assert services.labels.selectedRevision == "new";
    assert node.machines.services == old.machines.services;
    assert node.machines.node1.squashfs == "/new/squashfs";
    assert all.machines.services.toplevel == "/new/system" && all.machines.node1.toplevel == "/new/system";
    assert boot.machines == old.machines;
    assert !(absentImage.machines.services.rootDisk ? image);
    assert !(services.machines.services.sharedFileSystems ? config);
    assert configRemoved;
    assert builtins.all (m: !(m.sharedFileSystems ? config)) (builtins.attrValues noConfig.machines);
    assert builtins.all (m: m.sharedFileSystems.config == "/selected/configuration") (builtins.attrValues config.machines);
    assert builtins.all (mounts: !(builtins.hasAttr "/mnt/configuration" mounts)) (builtins.attrValues (guestMounts noConfig));
    assert builtins.all (mounts: mounts."/mnt/configuration".device == "config") (builtins.attrValues (guestMounts config));
    assert builtins.all refused mutations;
    assert !(noConfig.machines.services.sharedFileSystems ? webuiCredentials);
    assert enabledServices.containers.newadmin.condition && enabledServices.containers.newadmin.content.autoStart;
    assert webui.enable;
    assert webui.frontendPackage == selectedWebui.packages.x86_64-linux.frontend;
    assert webui.bffPackage == selectedWebui.packages.x86_64-linux.bff;
    assert webui.publicOrigin == "https://${domain}" && webui.api.version == "7.0";
    assert nixpkgs.lib.hasSuffix "/_auth/oauth2/authorize" webui.oauth.authorizeUrl;
    assert enabledServices.services.nginx.virtualHosts.${domain}.addSSL;
    assert builtins.elem "vpsadmin-devcluster-webui-seed.service"
      enabledServices.systemd.services."container@newadmin".content.requires;
    assert enabled.machines.services.sharedFileSystems.webuiCredentials == "/private/host-credentials";
    assert !(disabled.machines.services.sharedFileSystems ? webuiCredentials);
    assert !disabledServices.containers.newadmin.condition;
    assert !disabledServices.systemd.services.vpsadmin-devcluster-webui-seed.condition;
    assert !(builtins.hasAttr domain disabledServices.services.nginx.virtualHosts);
    assert mounted.machines.services.sharedFileSystems.webuiCredentials == "/private/host-credentials";
    assert !(ssh.machines.services.sharedFileSystems ? webuiCredentials);
    assert ssh.machines.services.sharedFileSystems == noConfig.machines.services.sharedFileSystems;
    assert ssh.machines.node1.sharedFileSystems == noConfig.machines.node1.sharedFileSystems;
    assert (guestMounts mounted).services."/mnt/vpsadmin-webui-credentials".device == "webuiCredentials";
    assert !(builtins.hasAttr "/mnt/vpsadmin-webui-credentials" (guestMounts ssh).services);
    assert ssh.labels.webuiCredentialsDelivery == "ssh";
    assert mounted.labels.webuiCredentialsDelivery == "mount";
    assert ssh.labels ? webuiCredentialsReceiver && !(mounted.labels ? webuiCredentialsReceiver);
    assert sshServices.systemd.services.vpsadmin-devcluster-webui-credentials.content.unitConfig.RequiresMountsFor ==
      "/var/lib/vpsadmin-devcluster-webui-credentials";
    assert nixpkgs.lib.hasInfix "--check" sshServices.systemd.services.vpsadmin-devcluster-webui-credentials.content.script;
    assert builtins.elem "vpsadmin-devcluster-webui-credentials.service"
      sshServices.systemd.services.vpsadmin-devcluster-webui-seed.content.requires;
    assert sshServices.systemd.services."container@newadmin".content.requires == [ "vpsadmin-devcluster-webui-seed.service" ];
    assert !(builtins.tryEval (builtins.deepSeq invalid.labels true)).success;
    assert retainedSsh.machines.node1 == old.machines.node1;
    assert retainedSsh.machines.services.sharedFileSystems == old.machines.services.sharedFileSystems;
    assert !(builtins.tryEval (builtins.deepSeq (project old "services" oldMountedProjection) true)).success;
    assert !(builtins.tryEval (builtins.deepSeq (project old "services" (next // {
      machines = builtins.removeAttrs next.machines [ "node1" ];
    })) true)).success;
    { lazyServices = true; retainedBoot = true; absentImagePreserved = true; selectedTargets = true;
      configExportAndGuestMount = true; webuiDeliveryModes = true; mountedDowngradeRefused = true;
      siteDefaultsFrontendBffOauthTlsMount = true; explicitDisableOverridesSiteDefaults = true;
      refusedLayoutChanges = builtins.length mutations + 2; }
  NIX
  Dir.mktmpdir('webui-projection') do |directory|
    enabled_provider = File.join(directory, 'enabled-provider')
    FileUtils.cp_r(provider, enabled_provider)
    File.chmod(0o600, File.join(enabled_provider, 'default-config.json'))
    defaults = JSON.parse(File.read(File.join(provider, 'default-config.json')))
    defaults['newWebui'] = { 'enable' => true }
    defaults.fetch('domains')['newadmin'] = 'newadmin.example.test'
    if ENV['PROJECTION_SITE_DEFAULTS']
      FileUtils.cp(ENV.fetch('PROJECTION_SITE_DEFAULTS'), File.join(enabled_provider, 'default-config.json'))
    else
      File.write(File.join(enabled_provider, 'default-config.json'), JSON.generate(defaults))
    end
    disabled = File.join(directory, 'disabled.json')
    File.write(disabled, JSON.generate('newWebui' => { 'enable' => false }))
    paths = %w[mount ssh invalid].to_h do |mode|
      path = File.join(directory, mode + '.json')
      File.write(path, JSON.generate('newWebui' => { 'enable' => true, 'credentialsDelivery' => mode },
                                    'domains' => { 'newadmin' => 'newadmin.example.test' }))
      [mode, path]
    end
    stdout, stderr, result = Open3.capture3({ 'PROJECTION_PROVIDER' => provider,
      'PROJECTION_ENABLED_PROVIDER' => enabled_provider, 'PROJECTION_WEBUI_DISABLED' => disabled,
      'PROJECTION_WEBUI_MOUNT' => paths.fetch('mount'), 'PROJECTION_WEBUI_SSH' => paths.fetch('ssh'),
      'PROJECTION_WEBUI_INVALID' => paths.fetch('invalid'),
      'PROJECTION_NIXPKGS' => nixpkgs, 'PROJECTION_VPSADMIN' => vpsadmin },
      'nix', 'eval', '--impure', '--json', '--expr', expression)
    abort stderr unless result.success?
    puts stdout
  end
end

# Evaluate only the real incident-file selection with tiny fixture directories.
# The module system merges its actual mkIf/mkForce definitions; no VM is selected.
def check_incident_policy_contract(root)
  stdout, stderr, result = Open3.capture3({ 'INCIDENT_POLICY_ROOT' => root },
    'nix', 'eval', '--impure', '--json', '--expr',
    '(builtins.getFlake (builtins.getEnv "INCIDENT_POLICY_ROOT")).inputs.nixpkgs.outPath')
  abort stderr unless result.success?
  nixpkgs = JSON.parse(stdout)
  expression = <<~'NIX'
    let
      pkgs = import (builtins.getEnv "INCIDENT_POLICY_NIXPKGS") { system = "x86_64-linux"; };
      lib = pkgs.lib;
      testModule = import (builtins.getEnv "INCIDENT_POLICY_ROOT" + "/dev-clusters/vpsadmin/nix/test.nix");
      vpsadmin = { outPath = builtins.path {
        path = builtins.getEnv "INCIDENT_POLICY_FIXTURE"; name = "incident-policy-smoke-source";
      }; };
      test = (testModule (builtins.mapAttrs (_: _: "") (builtins.functionArgs testModule) // {
        inherit lib vpsadmin;
        workspace = "/fixture"; slug = "incident-policy-smoke"; networkMode = "local";
        topology = builtins.getEnv "INCIDENT_POLICY_TOPOLOGY";
        clusterConfigFile = builtins.getEnv "INCIDENT_POLICY_CONFIG";
      })) { inherit pkgs; };
      services = (builtins.elemAt test.machines.services.config.imports 1) { inherit pkgs lib; config = { }; };
      components = [ "api" "supervisor" "databaseSetup" ];
      merged = lib.evalModules { modules = [ {
        options.vpsadmin = lib.genAttrs components (_: { configDirectory = lib.mkOption {
          type = lib.types.path; default = vpsadmin.outPath + "/tests/configs/vpsadmin/api";
        }; });
        config.vpsadmin = lib.genAttrs components (name: {
          configDirectory = services.vpsadmin.${name}.configDirectory;
        });
      } ]; };
      directory = merged.config.vpsadmin.api.configDirectory;
    in {
      directories = lib.genAttrs components (name: toString merged.config.vpsadmin.${name}.configDirectory);
      drvPath = if builtins.isAttrs directory then directory.drvPath else null;
      fixture = vpsadmin.outPath + "/tests/configs/vpsadmin/api";
    }
  NIX
  Dir.mktmpdir('devcluster-incident-policy') do |temporary|
    provider = File.join(temporary, 'provider')
    FileUtils.cp_r(File.join(root, 'dev-clusters/vpsadmin'), provider)
    FileUtils.cp(File.join(root, 'test/fixtures/vpsadmin-config.json'), File.join(provider, 'default-config.json'))
    fixture = File.join(temporary, 'fixture')
    config_dir = File.join(fixture, 'tests/configs/vpsadmin/api')
    FileUtils.mkdir_p([File.join(fixture, 'api/db/seeds'), config_dir])
    File.write(File.join(fixture, 'api/db/seeds/test.nix'),
      '{ location = { id = 1; domain = "example.test"; }; environment.id = 1; }')
    { 'incident_escalation.rb' => "fixture policy\n", 'hooks.rb' => "fixture hooks\n",
      'dataset_plans.rb' => "fixture plans\n", 'dataset_properties.rb' => "fixture properties\n" }.each do |name, text|
      File.write(File.join(config_dir, name), text)
    end
    selected = File.join(temporary, 'selected-policy.rb')
    selected_bytes = "# exact local snapshot\nraise 'must not execute during evaluation'\n"
    File.write(selected, selected_bytes)
    config = File.join(temporary, 'config.json')
    environment = { 'INCIDENT_POLICY_ROOT' => root, 'INCIDENT_POLICY_NIXPKGS' => nixpkgs,
      'INCIDENT_POLICY_FIXTURE' => fixture, 'INCIDENT_POLICY_CONFIG' => config,
      'INCIDENT_POLICY_TOPOLOGY' => 'single' }
    # Use a disposable copy only to supply the existing default-config.json input.
    expression = expression.sub('builtins.getEnv "INCIDENT_POLICY_ROOT" + "/dev-clusters/vpsadmin/nix/test.nix"',
      'builtins.getEnv "INCIDENT_POLICY_PROVIDER" + "/nix/test.nix"')
    environment['INCIDENT_POLICY_PROVIDER'] = provider
    evaluate = lambda do |values, topology = 'single', invalid: false|
      File.write(config, JSON.generate(values))
      environment['INCIDENT_POLICY_TOPOLOGY'] = topology
      out, err, status = Open3.capture3(environment, 'nix', 'eval', '--impure', '--json', '--expr', expression)
      if invalid
        abort "Invalid incidentPolicyFile accepted: #{values.inspect}" if status.success?
        next
      end
      abort err unless status.success?
      value = JSON.parse(out)
      abort 'Components selected different config directories' unless value.fetch('directories').values.uniq.length == 1
      value
    end
    absent = evaluate.call({})
    null = evaluate.call({ 'incidentPolicyFile' => nil })
    abort 'Absent/null changed original fixture identity' unless absent == null && absent.fetch('directories').values == [absent.fetch('fixture')] * 3
    chosen = evaluate.call({ 'incidentPolicyFile' => selected })
    profile = { 'storageProfile' => { 'enable' => true } }
    storage = evaluate.call(profile, 'storage')
    storage_null = evaluate.call(profile.merge('incidentPolicyFile' => nil), 'storage')
    abort 'Null changed storage profile identity' unless storage == storage_null
    storage_chosen = evaluate.call(profile.merge('incidentPolicyFile' => selected), 'storage')
    symlink = File.join(temporary, 'symlink.rb')
    File.symlink(selected, symlink)
    [false, true, 1, [], {}, '', 'relative.rb', File.join(temporary, 'missing.rb'), temporary, symlink].each do |invalid|
      evaluate.call({ 'incidentPolicyFile' => invalid }, invalid: true)
    end
    File.chmod(0, selected)
    begin
      evaluate.call({ 'incidentPolicyFile' => selected }, invalid: true)
    ensure
      File.chmod(0o600, selected)
    end
    # Snapshot contents already belong to the evaluated derivation, even if the
    # mutable host file changes before its tiny output is realized.
    File.write(selected, "# changed after evaluation\n")
    derivations = [chosen, storage, storage_chosen].map { |v| v.fetch('drvPath') }
    abort 'Expected only tiny config derivations' if derivations.any?(&:nil?)
    command = ['nix-store', '--realise', '--max-jobs', '1', '--cores', '1', *derivations]
    plan_out, plan_err, plan_status = Open3.capture3(*command, '--dry-run')
    abort plan_err unless plan_status.success?
    puts plan_out, plan_err
    missing = (plan_out + plan_err).scan(%r{/nix/store/[^\s]+\.drv}).uniq
    allowed = /-(?:vpsadmin-incident-policy-config|vpsadmin-storage-profile-config|vpsadmin-storage-profile\.json|incident_escalation\.rb)\.drv\z/
    if missing.any? { |path| !allowed.match?(path) } || (plan_out + plan_err).match?(/will be (?:fetched|substituted)/)
      abort 'Incident-policy smoke requires additional package realization; stop before building'
    end
    puts "incidentPolicyFile: selected only #{derivations.join(' ')}"
    out, err, status = Open3.capture3(*command)
    abort err unless status.success?
    directory = ->(value) { value.fetch('directories').fetch('api') }
    [chosen, storage_chosen].each do |value|
      abort 'Selected bytes changed after evaluation' unless File.binread(File.join(directory.call(value), 'incident_escalation.rb')) == selected_bytes
    end
    [ [absent, chosen], [storage, storage_chosen] ].each do |original, replacement|
      siblings = Dir.children(directory.call(original)) - ['incident_escalation.rb']
      abort 'Sibling names changed' unless siblings.sort == (Dir.children(directory.call(replacement)) - ['incident_escalation.rb']).sort
      siblings.each do |name|
        abort "Sibling #{name} changed" unless File.binread(File.join(directory.call(original), name)) == File.binread(File.join(directory.call(replacement), name))
      end
    end
    abort 'Storage hooks were lost' unless File.binread(File.join(directory.call(storage_chosen), 'hooks.rb')) == File.binread(File.join(root, 'dev-clusters/vpsadmin/nix/storage-profile/hooks.rb'))
    puts 'incidentPolicyFile: absent/null identity, exact snapshot, three components, invalid inputs and storage siblings passed'
  end
end

if ARGV == ['--incident-policy-only']
  check_incident_policy_contract(File.expand_path('..', __dir__))
  exit 0
end

if ARGV.first == '--projection-only'
  root = File.expand_path("..", __dir__)
  stdout, stderr, result = Open3.capture3({ 'PROJECTION_SOURCE' => root },
    'nix', 'eval', '--impure', '--json', '--expr', <<~'NIX')
      let repo = builtins.getFlake (builtins.getEnv "PROJECTION_SOURCE"); in {
        nixpkgs = repo.inputs.nixpkgs.outPath;
        vpsadmin = repo.inputs.devcluster-vpsadmin.outPath;
      }
    NIX
  abort stderr unless result.success?
  inputs = JSON.parse(stdout)
  Dir.mktmpdir('devcluster-projection') do |directory|
    provider = File.join(directory, 'provider')
    FileUtils.cp_r(File.join(root, 'dev-clusters/vpsadmin'), provider)
    FileUtils.cp(File.join(root, 'test/fixtures/vpsadmin-config.json'), File.join(provider, 'default-config.json'))
    # Match the installed provider's read-only default before copying the fixture.
    File.chmod(0o444, File.join(provider, 'default-config.json'))
    check_projection_contract(provider:, nixpkgs: inputs.fetch('nixpkgs'), vpsadmin: inputs.fetch('vpsadmin'))
  end
  exit 0
end

storage_profile = ARGV.delete('--storage-profile')
unless ARGV.length == 5
  abort 'Usage: devcluster_nix_smoke.rb PACKAGE VPSADMIN VPSADMINOS VPSF_STATUS VPSADMIN_WEBUI [--storage-profile]'
end
package, vpsadmin, vpsadminos, status, webui = ARGV

def run!(environment, *command)
  stdout, stderr, result = Open3.capture3(environment, *command)
  unless result.success?
    warn stderr
    abort "Command failed (#{result.exitstatus}): #{command.join(' ')}"
  end
  stdout.strip
end

Dir.mktmpdir('devcluster-nix-smoke') do |workspace|
  key = File.join(workspace, 'id_ed25519')
  run!({}, 'ssh-keygen', '-q', '-t', 'ed25519', '-N', '', '-f', key)
  certs = File.join(workspace, 'certs')
  FileUtils.mkdir_p(certs)

  %w[vpsadmin vpsadminos].each do |kind|
    source = File.join(package, 'share/vpsfree-dev-workspace/dev-clusters', kind)
    prefix = "#{kind.upcase}_DEVCLUSTER_"
    # Remove caller settings so an active development session cannot redirect
    # this check to its live configuration, credentials or source overrides.
    environment = ENV.keys.grep(/\AVPSADMIN(?:OS)?_DEVCLUSTER_/).to_h { |name| [name, nil] }
    environment.merge!(
      "#{prefix}WORKSPACE" => workspace,
      "#{prefix}SLUG" => 'packaging-smoke',
      "#{prefix}TOPOLOGY" => 'single',
      "#{prefix}SSH_PUBKEY" => "#{key}.pub",
      "#{prefix}CERT_DIR" => certs
    )
    overrides = ['--override-input', 'vpsadminos', "path:#{vpsadminos}"]
    if kind == 'vpsadmin'
      # A path override has no flake rev metadata; this store path still comes from the pinned input.
      environment["#{prefix}VPSADMIN_WEBUI_REVISION"] = '534caa83a5f97d2b40b4a126886649b14dc9e8d3'
      environment["#{prefix}VPSADMIN_WEBUI_DIRTY"] = '0'
      environment["#{prefix}VPSADMIN_WEBUI_SOURCE_KIND"] = 'pinned'
      overrides += [
        '--override-input', 'vpsadmin', "path:#{vpsadmin}",
        '--override-input', 'vpsadmin/vpsadminos', "path:#{vpsadminos}",
        '--override-input', 'vpsadminWebui', "path:#{webui}",
        '--override-input', 'vpsfStatus', "path:#{status}"
      ]
    end
    common = ['--impure', '--no-write-lock-file', *overrides]

    if kind == 'vpsadmin'
      nixpkgs = JSON.parse(run!({ 'PROJECTION_OS_SOURCE' => vpsadminos },
        'nix', 'eval', '--impure', '--json', '--expr',
        '(builtins.getFlake (builtins.getEnv "PROJECTION_OS_SOURCE")).inputs.nixpkgs.outPath'))
      check_projection_contract(provider: source, nixpkgs:, vpsadmin:)
      provenance = JSON.parse(run!(environment, 'nix', 'eval', *common, '--json',
                                   "path:#{source}#lib.webuiPackageProvenance"))
      abort 'WebUI frontend/BFF package provenance differs' unless provenance.fetch('frontend') == provenance.fetch('bff')
    end

    rendered = nil
    # Forcing drvPath evaluates the actual machine configuration without
    # realising its VM closure or starting a kernel build.
    %w[bridge local].each do |network|
      environment["#{prefix}NETWORK"] = network
      %w[defaults override].each do |variant|
        if variant == 'override'
          config = File.join(workspace, "#{kind}-override.json")
          cluster_overrides = {
            'network' => { 'bridge' => 'smoke-br0' },
            'nodes' => { 'node1' => { 'sshPort' => 32123 } }
          }
          # Exercise explicit disabled selection against the actual default
          # API input, which has no profile scheduler refresh option.
          cluster_overrides['storageProfile'] = { 'enable' => false } if kind == 'vpsadmin'
          File.write(config, JSON.generate(cluster_overrides))
          environment["#{prefix}CONFIG_FILE"] = config
        else
          environment["#{prefix}CONFIG_FILE"] = nil
        end
        result = JSON.parse(run!(environment, 'nix', 'eval', *common, '--json',
                                 '--apply', 'config: { drvPath = config.drvPath; text = config.text; }',
                                 "path:#{source}#cluster-config"))
        abort "Expected a configuration derivation, got #{result.inspect}" unless result.fetch('drvPath').end_with?('.drv')
        rendered = JSON.parse(result.fetch('text'))
        if kind == 'vpsadmin'
          if rendered.fetch('labels').key?('vpsadminPreservingSeed')
            abort 'Disabled storage profile emitted a preserving-seed marker'
          end
          abort 'Disabled WebUI unexpectedly added source labels' unless
            (rendered.fetch('labels').keys & %w[webuiSourceRevision webuiSourceDirty webuiSourceKind]).empty?
          abort 'Disabled WebUI unexpectedly added a credential mount' if rendered.fetch('machines').fetch('services').fetch('sharedFileSystems').key?('webuiCredentials')
        end
        defaults = JSON.parse(File.read(File.join(source, 'default-config.json')))
        networks = rendered.fetch('machines').fetch('node1').fetch('networks')
        if network == 'bridge'
          expected = variant == 'override' ? 'smoke-br0' : defaults.fetch('network').fetch('bridge')
          actual = networks.find { |entry| entry.fetch('type') == 'bridge' }.fetch('opts').fetch('link')
        else
          port = variant == 'override' ? 32123 : defaults.fetch('nodes').fetch('node1').fetch('sshPort')
          expected = "tcp:127.0.0.1:#{port}-:22"
          actual = networks.find { |entry| entry.fetch('type') == 'user' }.fetch('opts').fetch('hostForward')
        end
        unless actual == expected
          abort "#{kind}: #{network} #{variant} expected #{expected.inspect}, got #{actual.inspect}"
        end
        puts "#{kind}: #{network} #{variant} configuration evaluated"
      end
    end

    if kind == 'vpsadmin'
      retained = JSON.parse(JSON.generate(rendered))
      retained.fetch('machines').each_value do |machine|
        machine.fetch('sharedFileSystems')['vpsadminos'] = '/recorded/boot-export'
      end
      context = File.join(workspace, 'applied-vm-context.json')
      File.write(context, JSON.generate(retained))
      File.chmod(0o600, context)
      environment["#{prefix}APPLIED_CONFIG"] = context
      environment["#{prefix}UPDATE_TARGET"] = 'services'
      result = JSON.parse(run!(environment, 'nix', 'eval', *common, '--json',
                               '--apply', 'config: { drvPath = config.drvPath; text = config.text; }',
                               "path:#{source}#cluster-config"))
      projected = JSON.parse(result.fetch('text'))
      retained.fetch('machines').each do |name, machine|
        if name == 'services'
          %w[qemu virtiofsd sharedFileSystems rootDisk].each do |field|
            abort "Services update changed recorded #{field}" unless projected.fetch('machines').fetch(name).fetch(field) == machine.fetch(field)
          end
        else
          abort 'Services update changed an untouched descriptor' unless projected.fetch('machines').fetch(name) == machine
        end
      end
      environment["#{prefix}APPLIED_CONFIG"] = nil
      environment["#{prefix}UPDATE_TARGET"] = nil
      puts 'vpsadmin: services projection retains boot metadata and untouched descriptors'
    end

    if kind == 'vpsadmin'
      enabled = File.join(workspace, 'vpsadmin-enabled.json')
      File.write(enabled, JSON.generate(
        'newWebui' => { 'enable' => true },
        'domains' => { 'newadmin' => 'newadmin.smoke.example.test' }
      ))
      environment["#{prefix}CONFIG_FILE"] = enabled
      environment["#{prefix}WEBUI_CREDENTIALS_DIR"] = File.join(workspace, 'runtime-webui-credentials')
      environment["#{prefix}NETWORK"] = 'bridge'
      result = JSON.parse(run!(environment, 'nix', 'eval', *common, '--json',
                               '--apply', 'config: { drvPath = config.drvPath; text = config.text; }',
                               "path:#{source}#cluster-config"))
      rendered = JSON.parse(result.fetch('text'))
      mounts = rendered.fetch('machines').fetch('services').fetch('sharedFileSystems')
      assert_path = environment.fetch("#{prefix}WEBUI_CREDENTIALS_DIR")
      abort 'Enabled WebUI runtime mount is missing from services' unless mounts.fetch('webuiCredentials') == assert_path
      abort 'WebUI runtime mount leaked to a node' if rendered.fetch('machines').fetch('node1').fetch('sharedFileSystems').key?('webuiCredentials')
      expected_labels = {
        'webuiSourceRevision' => '534caa83a5f97d2b40b4a126886649b14dc9e8d3',
        'webuiSourceDirty' => 'false',
        'webuiSourceKind' => 'pinned',
        'webuiCredentialsDelivery' => 'mount'
      }
      abort 'WebUI source labels were not retained in the build' unless rendered.fetch('labels') == expected_labels
      puts 'vpsadmin: enabled bridge WebUI configuration evaluated'

      {
        "#{prefix}VPSADMIN_WEBUI_REVISION" => ['invalid', 'lowercase source revision'],
        "#{prefix}VPSADMIN_WEBUI_DIRTY" => ['unknown', 'source dirty value'],
        "#{prefix}VPSADMIN_WEBUI_SOURCE_KIND" => ['foreign', 'source kind']
      }.each do |name, (invalid, error)|
        original = environment.fetch(name)
        environment[name] = invalid
        _stdout, stderr, result = Open3.capture3(environment, 'nix', 'eval', *common, '--json',
                                                  '--apply', 'config: config.drvPath',
                                                  "path:#{source}#cluster-config")
        abort "Invalid #{name} was accepted" if result.success?
        unless stderr.include?(error)
          # This request uses only the fixed disposable smoke configuration.
          warn stderr
          abort "Invalid #{name} did not report #{error}"
        end
        environment[name] = original
      end

      environment["#{prefix}NETWORK"] = 'local'
      _stdout, stderr, result = Open3.capture3(environment, 'nix', 'eval', *common, '--json',
                                                '--apply', 'config: config.drvPath',
                                                "path:#{source}#cluster-config")
      abort 'Enabled local WebUI was accepted' if result.success?
      abort 'Enabled local WebUI did not report its routing limit' unless stderr.include?('requires bridge networking')
      puts 'vpsadmin: enabled local WebUI refused'

      if storage_profile
        profile_config = File.join(workspace, 'vpsadmin-storage-profile.json')
        File.write(profile_config, JSON.generate('storageProfile' => { 'enable' => true }))
        environment["#{prefix}CONFIG_FILE"] = profile_config
        environment["#{prefix}TOPOLOGY"] = 'storage'
        environment["#{prefix}NETWORK"] = 'local'
        result = JSON.parse(run!(environment, 'nix', 'eval', *common, '--json',
                                 '--apply', 'config: { drvPath = config.drvPath; text = config.text; }',
                                 "path:#{source}#cluster-config"))
        rendered = JSON.parse(result.fetch('text'))
        marker = JSON.parse(rendered.fetch('labels').fetch('vpsadminPreservingSeed'))
        abort 'Enabled storage profile marker differs from preserving seed policy' unless
          marker == { 'version' => 1, 'existingAssignments' => 'preserve' }
        abort 'Storage profile did not retain the actual storage topology' unless
          %w[node1 node2 storage1 services].all? { |machine| rendered.fetch('machines').key?(machine) }
        puts 'vpsadmin: enabled storage profile and actual services closure evaluated'

        File.write(profile_config, JSON.generate('storageProfile' => { 'enable' => true, 'enrollment' => false }))
        retired_result = JSON.parse(run!(environment, 'nix', 'eval', *common, '--json',
                                         '--apply', 'config: { drvPath = config.drvPath; text = config.text; }',
                                         "path:#{source}#cluster-config"))
        retired = JSON.parse(retired_result.fetch('text'))
        abort 'Retired storage profile lost its preserving seed marker' unless
          retired.fetch('labels').fetch('vpsadminPreservingSeed') == rendered.fetch('labels').fetch('vpsadminPreservingSeed')
        puts 'vpsadmin: retired storage profile retains preserving services closure'
        [nil, 'false'].each do |invalid|
          File.write(profile_config, JSON.generate('storageProfile' => { 'enable' => true, 'enrollment' => invalid }))
          _stdout, stderr, result = Open3.capture3(environment, 'nix', 'eval', *common, '--json',
                                                   '--apply', 'config: config.drvPath', "path:#{source}#cluster-config")
          abort 'Storage profile accepted nonboolean enrollment' if result.success?
          abort 'Invalid enrollment did not report the boolean boundary' unless stderr.include?('must be booleans')
        end
        File.write(profile_config, JSON.generate('storageProfile' => { 'enable' => true }))

        environment["#{prefix}TOPOLOGY"] = 'single'
        _stdout, stderr, result = Open3.capture3(environment, 'nix', 'eval', *common, '--json',
                                                 '--apply', 'config: config.drvPath', "path:#{source}#cluster-config")
        abort 'Enabled storage profile accepted an incomplete topology' if result.success?
        unless stderr.include?('requires storage topology')
          abort 'Invalid storage topology did not report the profile boundary'
        end
        puts 'vpsadmin: storage profile without a storage node refused'
        environment["#{prefix}TOPOLOGY"] = 'storage'
      end
    end

    output = run!(environment, 'nix', 'build', *common, '--no-link', '--print-out-paths', "path:#{source}#runner")
    executable = File.join(output, 'bin', "#{kind}-devcluster-runner")
    stdout, stderr, result = Open3.capture3(environment, executable)
    unless result.exitstatus == 2 && (stdout + stderr).start_with?('Usage: ')
      warn stdout + stderr
      abort "#{kind}: runner did not load successfully"
    end
    puts "#{kind}: runner built and loaded"
  end
end
