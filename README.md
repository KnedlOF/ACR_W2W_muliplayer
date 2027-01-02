# ACR W2W

Wheel to wheel for Assetto Corsa Rally: up to 4 of you on the same stage at the same time, seeing each other's real cars. No server to rent: one of you hosts. Unofficial fan tool, version 0.9.4. No game file is changed.

**[Download the newest version](https://github.com/KnedlOF/ACR_W2W_muliplayer/releases/latest)**

[![YouTube](https://img.shields.io/badge/YouTube-FF0000?style=for-the-badge&logo=youtube&logoColor=white)](https://www.youtube.com/@KnedlOF) [![Discord](https://img.shields.io/badge/Discord-5865F2?style=for-the-badge&logo=discord&logoColor=white)](https://discord.com/invite/FfVAAgvqkJ) [![Ko-fi](https://img.shields.io/badge/Ko--fi-FF5E5B?style=for-the-badge&logo=kofi&logoColor=white)](https://ko-fi.com/knedlof)

The others' cars are the game's own cars: their springs work, they dive when braking and lean in bends, their wheels lock and spin, and they throw up snow, dust and mud. You see their headlights, brake lights and flames from the exhaust, and they knock over cones, signs and poles. **You can hit each other:** a knock is shared between the two cars by weight and speed, with the sound and the damage that go with it, and nobody drives through anybody. Over the internet each of you sees a knock a little differently.

What the game doesn't allow is a second driver at the pedals. So the others' cars are shown where they really are instead of being driven on your PC, and their driver's hands don't move. You hear the car nearest to you in full (engine, exhaust, turbo, gearbox and tyres), the next one's engine and exhaust, and only the engine of the third: more at once makes the game's sound crackle. Damage is shown on everybody's car: doors, bonnets and bumpers that hang or are gone. Dents are only seen on your own car.

## Install (everybody)

Download [ACR_W2W.zip](https://github.com/KnedlOF/ACR_W2W_muliplayer/releases/latest/download/ACR_W2W.zip), close the game, then pick one way:

**With the installer:** unpack the zip anywhere and double-click `Install.bat`. It finds the game through Steam, adds the mod loader (UE4SS) if you have none, and leaves your other mods alone. If Windows warns about it, choose **More info > Run anyway**.

**With ACR Launcher:** do not unpack the zip, drop it on the launcher's window and install **ACR W2W**. It adds the mod loader too if you have none.

**By hand:** in Steam, right-click the game > **Manage > Browse local files**, open `acr\Binaries\Win64` and unpack the zip into that folder. `dwmapi.dll` ends up next to `acr.exe`. If you already have UE4SS, for example from ACR Recce, only take the folder `ue4ss\Mods\ACR W2W`.

Then start the game from Steam as always. There is no extra program to open. A newer version installs the same way, over the old one.

To remove it, close the game and open `Uninstall.bat`, or delete `ue4ss\Mods\ACR W2W`. The mod loader stays, because other mods may use it.

## Race

1. In the game: **Multiplayer > Wheel to Wheel**.
2. **The host** chooses who can come:
   - **Host a public race:** it is in the list of races, and anyone can join.
   - **Host a private race:** only friends you invite through Steam, or people who have the **code** on the page. The code is covered, so nobody sees it on a stream; click to show it.
3. **The others** press **Find a race** and pick one from the list, or **Join with a code** and type the code. Or they accept the host's Steam invitation.
   The host sends one with **Invite others**: **STEAM** opens the list of friends, **COPY** copies the code to paste into a message.
4. **The host** presses **To the stage** and picks the stage, the weather and the time of day. Only when the host has started the stage can the others press it too. They get the same stage, weather and time; only the car is theirs to choose.
5. When all are on the stage the race starts by itself: you are put on the grid, the engine is started and the car is locked until GO, as at the start of a normal stage.
6. While you drive, the **PLAYERS** board shows the order, how far away everybody is and the time of their last sector. A small mark in the player's colour floats over each car; the name joins it for a few seconds when a car comes into view or you change places, and close by there is nothing in the way at all.
7. After the finish drive on to the **marshal** and stop there, as in any rally. The leaderboard then shows everybody's times and sectors, and fills up as the others come in.
8. The host presses **F9** for another race.

**Replay:** open the pause menu and choose **Replay**. All cars are in it, and you can pause, rewind and jump as usual. The race goes on for you when you come back.

Off the road or on the roof? **Hold the game's respawn key** for a second (R, Y on a gamepad, or the button you set on your wheel).

The host can also set, with the mouse or with the arrow keys and Enter:

- **Starting order:** drag a player up or down in the list. Or choose **RESULT** (the last winner first) or **RANDOM**.
- **Seconds between cars:** a slider. Start one after another. Everybody's time counts from their own start.
- **Start by itself:** turn it off to start with F9 when you like.
- **Settings** has the rest: public or private, names over cars, the mirror, the dust clouds, the public IP and the test drivers.
- **Rear view mirror** (in the settings), only for you: a small mirror at the top of the screen, with the dust behind you. It is on; turn it off if you don't want it or need the few pictures a second it costs.
- **Dust clouds behind cars** (in the settings), for everybody: **FULL** as in the game, or **LESS**, which takes away the cloud of snow or dust that hangs behind the others, so you see past them. In the replay your own car has none either. Flying snow and stones stay.
- **Laps**, 1 to 20, on every stage that goes round, such as Livigno, also on circuits from mods. The row appears once you have picked such a stage. Everybody starts on the grid before the line, not in the pits. The race ends at the line after the last lap: stop anywhere, there is no marshal. Who cuts a corner is found again where they come back to the road; who leaves out half a lap has to drive it again.

Everybody starts every race with a whole car, also after a restart.

**With a controller:** the d-pad or the left stick moves and changes values, A presses, B goes back. A code or an address can only be typed on a keyboard, but **Paste an invitation** works.

Everybody sets **Names over cars** in the **Settings** for themselves: **SMART** as above, **ALWAYS** or **OFF**.

It runs in the game's Free Practice, but only when you go there with **To the stage**: Free Practice from the game's own menu stays as it always was. It can't touch the leaderboards or the game's own online mode. The game's own start procedure and penalties are off while you are in a race of ours.

**Stages from mods** work like the game's own: the host picks one, and everybody who has the mod too can join.

## Through Steam, or without

Hosting goes through Steam: no address, no open port, nothing to install. The race itself still runs in the host's game.

What the others can see: a public race shows your Steam name, the stage, the number of players and roughly where you are in Steam's network, so the list can show the ping. A private race shows none of that. Steam usually carries the packets itself, and then nobody sees your IP address; whether it may ever use a direct line is your choice in Steam under **Settings > In Game > Steam Networking**.

Without Steam it also works, with the IP address and the code under **Join with a code**:

- **Same house:** the host's page shows the address.
- **Over the internet:** everybody installs the same virtual network, such as Tailscale, before the host opens the race. Or the host turns on **Use public IP** in the settings and passes UDP port 27960 on to their PC in the router (port forwarding). To find the public address, the mod asks a public STUN server of Google or Cloudflare, and only when you turn this on. Only give the address to people you know.

## Try it alone

Host a race and set **Test drivers** in the **Settings** to 1, 2 or 3.

## If something is off

- **"Not the same version":** everybody needs the same version of ACR W2W. 0.9.1 and newer can play together, but not with 0.9 or any older one.
- **It runs slower with others close by:** three more whole cars cost something. With three around you expect about a quarter less (88 down to 61-66 on our test PC, in Sweden).
- **No Wheel to Wheel tile:** the zip is unpacked in the wrong place. `dwmapi.dll` must be next to `acr.exe`.
- **A short hitch every second, even alone:** if you also use ACR Recce and moved its folder, open ACR Recce from the new place and put it in the game again.
- **A short hitch when others come or go:** the game's physics sorts them in. It passes after a few seconds.
- **"Steam doesn't answer":** is Steam online? The way with the IP address works all the same.
- **"No race with this code":** a letter is wrong, or the host has closed the race.
- **"No answer from the host":** wrong address, or the host's firewall or router blocks the port.
- **"You don't have the host's stage":** the page says which one. Is it from a mod, such as Costa Brava, download and install that mod, then start the game again. Everybody needs the same version of it. The host sees who doesn't have the stage, and can pick another one or start without them.
- **You don't see somebody:** they are on another stage, or not in Free Practice.
- **Somebody's car is a Citroen Xsara and shouldn't be:** they drive a car from a mod. Everybody sees the standard livery of a car, not your own.
- Don't use it together with the Recce mode of ACR Recce: pick the normal Free Practice.

## Is there a newer version?

The Wheel to Wheel page tells you. For that the mod reads one small file from this page on GitHub each time the game starts. It sends nothing about you, and it downloads and installs nothing by itself.

## For developers

`build.bat` builds the network library with the compilers that come with Windows, `test.bat` runs the checks, `package.bat` makes the zip, `setup` holds its installer. `src\Net.cs` is the network, `src\Bridge.cs` the link to the game, `src\InGame.cs` what the menu orders, `src\Door.il` how the game opens the library, `game\ACR W2W\Scripts` the part inside the game. UE4SS in `game\loader` is by its own authors, under the MIT License.

## Thanks

To [TechnoJaguar](https://github.com/TechnoJaguar), whose [fork of this mod](https://github.com/TechnoJaguar/acr-w2w-mod) found many of the problems fixed in 0.9.4.

## License

The code is under the MIT License, see `LICENSE`. UE4SS, in `game\loader`, is by its own authors and also under the MIT License; its text is installed with it. Assetto Corsa Rally, its cars, stages and artwork belong to their owners and are not covered.
