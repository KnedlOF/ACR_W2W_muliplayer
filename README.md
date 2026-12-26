# ACR W2W

Wheel to wheel for Assetto Corsa Rally: up to 4 of you on the same stage at the same time, seeing each other's real cars. No server to rent: one of you hosts. Unofficial fan tool, version 0.4. No game file is changed.

The others drive with the game's own physics: suspension, tyres on the ground, dust, leaves and mud. You see their headlights, brake lights and flames from the exhaust, and they knock over cones, signs and poles. **You can lean on each other:** cars push each other away softly instead of being thrown around. Over the internet each of you sees a knock a little differently.

What the game doesn't allow is a second driver at the pedals. So the others' cars are guided to where they really are, the driver's hands don't move, and damage to their car isn't shown on yours.

## Install (everybody)

Download [ACR_W2W.zip](https://github.com/KnedlOF/ACR_W2W_muliplayer/raw/main/ACR_W2W.zip), close the game, then pick one way:

**With the installer:** unpack the zip anywhere and double-click `Install.bat`. It finds the game through Steam, adds the mod loader (UE4SS) if you have none, and leaves your other mods alone. If Windows warns about it, choose **More info > Run anyway**.

**By hand:** in Steam, right-click the game > **Manage > Browse local files**, open `acr\Binaries\Win64` and unpack the zip into that folder. `dwmapi.dll` ends up next to `acr.exe`. If you already have UE4SS, for example from ACR Recce, only take the folder `ue4ss\Mods\ACR W2W`.

Then start the game from Steam as always. There is no extra program to open. A newer version installs the same way, over the old one.

To remove it, close the game and open `Uninstall.bat`, or delete `ue4ss\Mods\ACR W2W`. The mod loader stays, because other mods may use it.

## Race

1. In the game: **Multiplayer > Wheel to Wheel**.
2. **The host** presses **Host a race**. The page then shows an **IP address** and a **code**: tell the others both. If Windows asks about the firewall, allow it.
3. **The others** press **Join a race**, type the IP address and the code, and press **Join**.
   Shorter: the host presses **Copy the invitation** and sends that line. Whoever copies it before opening **Join a race** finds both fields filled in.
4. Everybody presses **To the stage** and picks the **same stage** as the host, any car.
5. When all are on the stage the race starts by itself: you are put on the grid and get 12 seconds to start your engine. Your car is held until GO.
6. The first to finish starts first in the next race. The host presses **F9** for another one.

**Seconds between cars** lets you start one after another. Everybody's time counts from their own start.

It runs in the game's Free Practice, so it can't touch the leaderboards or the game's own online mode. The game's start procedure and penalties are off while you are in a race of ours.

## Which address?

- **Same house:** nothing to do, the host's page shows the right address.
- **Over the internet, easiest:** everybody installs the same virtual network, such as Tailscale, before the host presses **Host a race**. The page then shows that address.
- **Over the internet, without that:** the host forwards the UDP port (27960) to their PC in the router, and tells the others their public address (not the one on the page) and the code.

Only give the address and code to people you know.

## Try it alone

Host a race and set **Test drivers** to 1, 2 or 3.

## If something is off

- **"Not the same version":** everybody needs the same version of ACR W2W. 0.4 doesn't play with 0.3 or older.
- **It runs slower with others close by:** real physics costs something. Three cars right around you take about a quarter of the frame rate (80 down to about 60 on our test PC).
- **No Wheel to Wheel tile:** the zip is unpacked in the wrong place. `dwmapi.dll` must be next to `acr.exe`.
- **A short hitch every second, even alone:** if you also use ACR Recce and moved its folder, open ACR Recce from the new place and put it in the game again.
- **"No answer from the host":** wrong address, or the host's firewall or router blocks the port.
- **You don't see somebody:** they are on another stage, or not in Free Practice.
- **Somebody's car is a Citroen Xsara and shouldn't be:** they drive a car from a mod. Everybody sees the standard livery of a car, not your own.
- Don't use it together with the Recce mode of ACR Recce: pick the normal Free Practice.

## For developers

`build.bat` builds the network library with the compilers that come with Windows, `test.bat` runs the checks, `package.bat` makes the zip, `setup` holds its installer. `src\Net.cs` is the network, `src\Bridge.cs` the link to the game, `src\InGame.cs` what the menu orders, `src\Door.il` how the game opens the library, `game\ACR W2W\Scripts` the part inside the game. UE4SS in `game\loader` is by its own authors, under the MIT License.
