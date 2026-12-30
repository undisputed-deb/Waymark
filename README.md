# Waymark

## What is this

Waymark is an iPhone app that helps you decide how to get somewhere. You type where you want to go and it puts public transit, ride share and walking next to each other. For each choice you see how long it takes, what it costs and how much CO2 it puts out.

I built it because choosing a trip usually means jumping between a maps app, Uber, Lyft and the train status page. I wanted one screen that answers "which way should I go right now?"

On your phone the app shows the name **Legwise**.

| Every option side by side | The trade off in one sentence | One trip, step by step |
| --- | --- | --- |
| <img src="ios/screenshots/results-light.png" width="240" alt="List of ride options with price, time and CO2"> | <img src="ios/screenshots/tradeoff-light.png" width="240" alt="Card comparing transit, ride and a mix of both"> | <img src="ios/screenshots/detail-light.png" width="240" alt="Route on a map with service alerts below"> |

| Ask in English | Ask in Bangla |
| --- | --- |
| <img src="ios/screenshots/chat-english.png" width="240" alt="Chat answering in English"> | <img src="ios/screenshots/chat-bengali.png" width="240" alt="Chat answering in Bangla"> |

The screenshots use made up sample places.

## How to use it

### Using the app

1. Open the **Plan** tab. Your current location is the starting point, or you can search for another one.
2. Search for where you want to go. You can save Home and Work so you don't type them again.
3. Tap **Find routes**.
4. Switch between **Transit**, **Ride** and **Walk**. You can sort by time, price, CO2, number of transfers or how much walking there is.
5. Tap a route to see the map, each step, service alerts and broken elevators. From a ride you can jump straight into Uber or Lyft.

If typing into search boxes isn't your thing, open the **Ask** tab and talk to it normally. Try "I want to go to Times Square" and then ask "how much?" or "what's the fastest?". It answers in English or Bangla, including Bangla typed in English letters like "ami Times Square jabo".

### Running it on your Mac

You need a Mac with Xcode, plus Node.js and XcodeGen (`brew install node xcodegen`).

Start the small server first:

```bash
cd backend
npm install
cp .dev.vars.example .dev.vars
# open .dev.vars and put your email or website after CONTACT=
npm run dev
```

The free transit service asks for a way to reach whoever is calling it, which is why you add that contact line. Your `.dev.vars` file stays on your computer.

Then open the app in a second terminal:

```bash
cd ios
xcodegen generate
open Legwise.xcodeproj
```

Pick an iPhone simulator in Xcode and press the play button.

### Good to know

* Trips work inside the United States, up to 100 miles.
* Ride prices are my own estimate from distance and time. They are not quotes from Uber or Lyft, so check the real price in their app.
* Transit fares and live service alerts cover New York City.
* The app asks for your location only while you are using it. Your start and end points go to the transit service to find routes.

## Impact (XYZ: did X, measured by Y, by doing Z)

* **Put a whole trip decision on one screen**, returning 13 route options for a real New York trip (Shepard Hall to 270 Park Avenue), by combining Apple Maps walking and driving directions with live public transit data.
* **Opened the app to people who find map apps confusing**, covering 2 languages and Bangla typed in English letters, by building a chat that answers trip questions and follow ups.
* **Kept the running cost of data at $0 in API fees**, with no paid map, transit or AI service, by using Apple MapKit, Transitous and the public MTA feeds and by writing the chat logic myself.
* **Made changes safe to ship**, with 91 automated tests (70 app logic, 6 full screen walkthroughs and 15 server), by testing the fare math, route sorting, chat understanding and server data handling.
* **Showed the climate cost of every choice**, with a CO2 number for walking, driving, bus and train trips, by applying published EPA and Union of Concerned Scientists figures and explaining the math inside the app.

This is a new project, so these numbers describe what the app does and how it was tested. They are not user counts.

## Tech stack

**iPhone app**

* Swift 6 and SwiftUI, for iOS 17 and newer
* Swift concurrency (async and await) so the screen stays responsive while routes load
* Observation for app state
* SwiftData to remember saved places and paid trips on the phone
* MapKit for maps, place search and walking and driving directions
* Core Location for your current position
* XcodeGen to create the Xcode project from one small file

**Server**

* TypeScript on Cloudflare Workers, run locally with Wrangler
* Transitous for transit routes and departure times
* MTA public feeds for service alerts and elevator outages

**Testing and code quality**

* Swift Testing for logic, XCTest for screen walkthroughs, the Node test runner for the server
* SwiftLint and SwiftFormat
