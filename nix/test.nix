# Frisches System, nur das Modul und rice.users: steht danach die Rice?
{ testers, self }:

testers.runNixOSTest {
  name = "rice";
  nodes.machine = {
    imports = [ self.nixosModules.default ];
    rice.users = [ "anna" ];
    users.users.anna = { isNormalUser = true; uid = 1000; };
    services.greetd = {
      enable = true;
      settings.default_session = { command = "start-hyprland"; user = "anna"; };
    };
    virtualisation = { memorySize = 4096; cores = 4; diskSize = 4096; qemu.options = [ "-vga none" "-device virtio-vga" ]; };
  };
  testScript = ''
    machine.wait_for_unit("rice-setup-anna.service")
    home = "/home/anna"
    for f in ["hypr/hyprland.lua", "quickshell/dynamic-island/shell.qml", "hypr/scheme/current.lua"]:
        machine.succeed(f"runuser -u anna -- test -w {home}/.config/{f}")
    machine.succeed(f"test -x {home}/.config/dynamic-island/scripts/hypr-profile")
    machine.succeed(f"find {home}/Pictures/Wallpapers -name '*.*' | grep -q .")

    # die Shell laeuft in der Sitzung
    machine.wait_until_succeeds("pgrep -u anna -x '.quickshell-wra'", timeout=120)
    machine.sleep(15)
    print(machine.execute("cat /run/user/1000/quickshell/by-id/*/log.log | tail -40")[1])
    machine.screenshot("desktop")

    # gleicher Stand: ein zweiter Lauf fasst nichts an
    machine.succeed(f"echo meins >> {home}/.config/hypr/apps.lua")
    machine.succeed("systemctl restart rice-setup-anna")
    machine.succeed(f"grep -q meins {home}/.config/hypr/apps.lua")
    # neuer Stand: Repo-Dateien frisch, eigene Einstellungen bleiben
    machine.succeed(f"echo '{{}}' > {home}/.config/dynamic-island/plugins.json; echo meins > {home}/.config/dynamic-island/scenes.json; echo alt > {home}/.local/state/dynamic-island/flake-stand")
    machine.succeed("systemctl restart rice-setup-anna")
    machine.fail(f"grep -q meins {home}/.config/hypr/apps.lua")
    machine.succeed(f"test -f {home}/.config/dynamic-island/plugins.json")
    machine.succeed(f"grep -q meins {home}/.config/dynamic-island/scenes.json")
  '';
}
