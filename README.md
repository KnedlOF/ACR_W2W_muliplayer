# ACR W2W

Wheel to wheel for Assetto Corsa Rally: up to 4 of you on the same stage at the same time, seeing each other's real cars. No server to rent: one of you hosts. Unofficial fan tool, version 0.2. No game file is changed.

The others drive with the game's own physics: suspension, tyres on the ground, dust, leaves, mud and damage. **The cars are solid: you can hit each other.** Over the internet each of you sees a knock a little differently.

What the game doesn't allow is a second driver at the pedals. So the others' cars are guided to where they really are, their brake lights stay off, and the driver's hands don't move.

## Install (everybody)

1. Unpack the zip anywhere and open `ACR W2W.exe`.
2. With the game closed, press **Put in the game**. This also adds the mod loader (UE4SS) if you have none.
3. Start the game from Steam as always.

To remove it later, press **Take out of the game** with the game closed.

## Race

1. **The host** presses **Host a race** and gives the others the code, their address and the port. If Windows asks about the firewall, allow it.
2. **The others** type the address and the code and press **Join**.
3. Everybody: **Racing > Free Practice**, the **same stage** as the host, any car, then start the stage.
4. When all are on the stage the race starts by itself: you are put on the grid and get 12 seconds to start your engine. Your car is held until GO.
5. The first to finish starts first in the next race. The host presses **F9** in the game for another one.

**Seconds between cars** lets you start one after another. Everybody's time counts from their own start.

The mod only works in Free Practice, so it can't touch the game's leaderboards or its own online mode. The game's start procedure and penalties are off while you are connected.

## Which address?

- **Same house:** one of the addresses the host's app shows, usually 192.168...
- **Over the internet, easiest:** everybody installs the same virtual network, such as Tailscale, and uses the host's address in it.
- **Over the internet, without that:** the host forwards the UDP port (27960) to their PC in the router and gives out their public address.

Only give the address and code to people you know.

## Try it alone

Host a race and set **Test drivers** to 1, 2 or 3. **over a bad connection** adds delay and lost packets, to see what that looks like.

## If something is off

- **"Not the same version":** everybody needs the same version of ACR W2W. 0.2 and 0.1 don't work together.
- **It runs slower with others close by:** real physics costs something. Three cars around you took about a third of the frame rate when we tried it.
- **"The mod in it doesn't answer":** close Steam, open it from its own shortcut, and start the game again.
- **"No answer from the host":** wrong address, or the host's firewall or router blocks the port.
- **You don't see somebody:** they are on another stage, or not in Free Practice.
- **Somebody's car is a Citroen Xsara and shouldn't be:** they drive a car from a mod. Everybody sees the standard livery of a car, not your own.
- Don't use it together with the Recce mode of ACR Recce: pick the normal Free Practice.

## For developers

`build.bat` builds the app with the compiler that comes with Windows, `test.bat` runs the checks, `package.bat` makes the zip. `src\Net.cs` is the network, `src\Bridge.cs` the link to the game, `game\ACR W2W\Scripts` the part inside the game. UE4SS in `game\loader` is by its own authors, under the MIT License.
