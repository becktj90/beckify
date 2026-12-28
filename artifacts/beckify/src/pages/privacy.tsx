import { Shield } from "lucide-react";
import { Layout } from "@/components/Layout";
import { FadeIn } from "@/components/FadeIn";
import { SectionHeader } from "@/components/SectionHeader";
import { SchemaHead, SITE_URL, toCanonicalUrl } from "@/components/seo/SchemaHead";
import { PAGE_SEO } from "@/data/seo-copy.mjs";

const PRIVACY_URL = toCanonicalUrl("/privacy");
const CONTACT_EMAIL = "trevorjohnbeck@gmail.com";

const pageSchema = {
  "@context": "https://schema.org",
  "@type": "WebPage",
  "@id": `${PRIVACY_URL}#webpage`,
  url: PRIVACY_URL,
  name: "Privacy Policy — Beckify iOS",
  about: {
    "@type": "MobileApplication",
    name: "Beckify",
    operatingSystem: "iOS, iPadOS",
    applicationCategory: "ProductivityApplication",
    isAccessibleForFree: true,
    identifier: "com.beckify.toolbox",
  },
};

export default function PrivacyPage() {
  return (
    <Layout showAds={false}>
      <SchemaHead
        title={PAGE_SEO["/privacy"].title}
        description={PAGE_SEO["/privacy"].description}
        path="/privacy"
        type="article"
        schema={pageSchema}
      />
      <FadeIn>
        <SectionHeader
          title="Privacy Policy"
          level="h1"
          subtitle="Beckify for iPhone and iPad. Photos upload only when you tap Analyze, and Crew Talk asks first."
          icon={Shield}
        />
      </FadeIn>

      <FadeIn delay={0.05}>
        <article className="space-y-10 max-w-3xl text-[var(--foreground)]">
          <dl className="grid grid-cols-1 sm:grid-cols-[10rem_1fr] gap-x-6 gap-y-3 text-sm leading-relaxed">
            <dt className="text-[var(--muted)]">Product</dt>
            <dd>Beckify (bundle ID <code className="font-mono text-[0.9em]">com.beckify.toolbox</code>)</dd>
            <dt className="text-[var(--muted)]">Platforms</dt>
            <dd>iPhone and iPad, with CarPlay</dd>
            <dt className="text-[var(--muted)]">Developer</dt>
            <dd>Trevor Beck</dd>
            <dt className="text-[var(--muted)]">Contact</dt>
            <dd>
              <a className="text-[var(--accent)] underline-offset-4 hover:underline" href={`mailto:${CONTACT_EMAIL}`}>
                {CONTACT_EMAIL}
              </a>
            </dd>
            <dt className="text-[var(--muted)]">Public URL</dt>
            <dd>
              <a className="text-[var(--accent)] underline-offset-4 hover:underline" href={PRIVACY_URL}>
                {PRIVACY_URL}
              </a>
            </dd>
            <dt className="text-[var(--muted)]">Last updated</dt>
            <dd>26 December 2026</dd>
          </dl>

          <p className="text-base leading-relaxed text-[var(--muted)]">
            This is the privacy policy for the native Beckify iOS and iPadOS app. It is hosted at{" "}
            <a className="text-[var(--accent)] underline-offset-4 hover:underline" href={PRIVACY_URL}>
              {PRIVACY_URL}
            </a>{" "}
            (and https://beckify.com/privacy/). It describes the app, not the beckify.com website.
          </p>

          <p className="text-base leading-relaxed">
            Apple’s App Privacy label for this app lists <strong>Photos</strong> (when you tap{" "}
            <strong>Analyze</strong>), <strong>Other User Content</strong> and <strong>Audio Data</strong> (when
            you allow online translation in Crew Talk), and <strong>Coarse Location</strong> (weather and air
            quality in Drive). All are for App Functionality, not linked to an account, and
            not used for tracking. Other sensor readings, car readings, and Saved Jobs stay on the device.
          </p>

          <section className="space-y-3">
            <h2 className="font-display text-xl font-bold tracking-tight">What the app does not collect</h2>
            <p className="text-base leading-relaxed">
              Beckify does not collect, sell, share, or transmit personal data for advertising, analytics, or
              tracking.
            </p>
            <ul className="list-disc space-y-2 pl-5 text-base leading-relaxed">
              <li>No analytics or crash-reporting SDKs</li>
              <li>No advertising identifier (IDFA) and no tracking across apps or websites</li>
              <li>No user accounts, sign-in, or cloud sync</li>
              <li>No ads, store checkout, or Amazon links</li>
              <li>The app does not wrap or load beckify.com in a web view</li>
              <li>
                The app is a toolbox of field calculators, homework calculators, and sensors, plus a Drive tab
                for your car and a Map tab for directions. It is not a website project gallery.
              </li>
            </ul>
            <p className="text-base leading-relaxed">
              Optional links the user may tap (
              <a className="text-[var(--accent)] underline-offset-4 hover:underline" href={SITE_URL}>
                {SITE_URL}
              </a>{" "}
              and{" "}
              <a className="text-[var(--accent)] underline-offset-4 hover:underline" href={`mailto:${CONTACT_EMAIL}`}>
                mailto:{CONTACT_EMAIL}
              </a>
              ) open in the system browser or mail app. Those destinations are not part of in-app data
              collection.
            </p>
          </section>

          <section className="space-y-3">
            <h2 className="font-display text-xl font-bold tracking-tight">
              Sensors and permissions
            </h2>
            <p className="text-base leading-relaxed">
              Permissions are requested only when the related tool is used, not at launch (except iOS may show
              the system sheet the first time that tool starts).
            </p>
            <div className="overflow-x-auto rounded-xl border border-[var(--border)]">
              <table className="w-full min-w-[32rem] text-left text-sm">
                <caption className="sr-only">
                  App permissions, the tools that use them, and what happens on device
                </caption>
                <thead>
                  <tr>
                    <th className="border-b border-[var(--border)] p-3 font-semibold">Permission</th>
                    <th className="border-b border-[var(--border)] p-3 font-semibold">Tools</th>
                    <th className="border-b border-[var(--border)] p-3 font-semibold">What happens</th>
                  </tr>
                </thead>
                <tbody>
                  <tr>
                    <td className="border-b border-[var(--border)] p-3 align-top">Microphone</td>
                    <td className="border-b border-[var(--border)] p-3 align-top">Noise Meter and other sound tools; Crew Talk</td>
                    <td className="border-b border-[var(--border)] p-3 align-top">
                      Sound tools show relative levels from live audio. Not recorded, not uploaded, not a
                      calibrated sound level meter. Crew Talk turns speech into text on your device, except in
                      Auto-detect with online translation allowed (see Crew Talk below).
                    </td>
                  </tr>
                  <tr>
                    <td className="border-b border-[var(--border)] p-3 align-top">Bluetooth</td>
                    <td className="border-b border-[var(--border)] p-3 align-top">Drive and Map tabs; BLE Scanner; Stillness Anomaly Watch</td>
                    <td className="border-b border-[var(--border)] p-3 align-top">
                      Drive reads your car through the OBD-II adapter you choose. The other tools read nearby
                      Bluetooth devices. Not uploaded.
                    </td>
                  </tr>
                  <tr>
                    <td className="border-b border-[var(--border)] p-3 align-top">Location (When In Use)</td>
                    <td className="border-b border-[var(--border)] p-3 align-top">Drive and Map tabs; Position; Ground Speed; Wi-Fi Path; Solar Design Wizard</td>
                    <td className="border-b border-[var(--border)] p-3 align-top">
                      Speed, coordinates, the current Wi-Fi network, and an on-device coverage sketch. Not used
                      at launch. The toolbox tools do not upload it. Drive and Map send it as described below.
                    </td>
                  </tr>
                  <tr>
                    <td className="border-b border-[var(--border)] p-3 align-top">Local Network</td>
                    <td className="border-b border-[var(--border)] p-3 align-top">Wi-Fi Path (optional); Cellular Path (optional)</td>
                    <td className="border-b border-[var(--border)] p-3 align-top">
                      TCP connect timing to a LAN or default-gateway host you choose. Public hosts such as
                      1.1.1.1, and Online / Captive to captive.apple.com, do not need this permission.
                    </td>
                  </tr>
                  <tr>
                    <td className="border-b border-[var(--border)] p-3 align-top">Camera</td>
                    <td className="border-b border-[var(--border)] p-3 align-top">Motor Nameplate OCR; Panel Directory</td>
                    <td className="border-b border-[var(--border)] p-3 align-top">
                      A still photo. On-device Vision runs first. Taking or choosing a photo does not upload it.
                      A photo leaves this device only after you tap Analyze.
                    </td>
                  </tr>
                  <tr>
                    <td className="p-3 align-top">Motion &amp; Fitness</td>
                    <td className="p-3 align-top">Barometer; Bubble Level and other motion tools; the Drive barometer card</td>
                    <td className="p-3 align-top">
                      Pressure, relative altitude, tilt, heading, and acceleration. Requested only when you open
                      one of these. Not uploaded. Devices without a barometer show unavailable
                      instead of crashing.
                    </td>
                  </tr>
                </tbody>
              </table>
            </div>
            <p className="text-base leading-relaxed">
              Battery and thermal state are local diagnostics.
            </p>
            <p className="text-base leading-relaxed">
              iOS does <strong>not</strong> give third-party apps Wi-Fi RSSI in dBm. The Wi-Fi Path tool leads
              with <strong>Online / Captive</strong> (Apple hotspot-detect) and shows Apple’s public 0…1{" "}
              <code className="font-mono text-[0.9em]">signalStrength</code> (percent and bars) and an
              on-device coverage sketch. It does not invent dBm.
            </p>
          </section>

          <section className="space-y-3">
            <h2 className="font-display text-xl font-bold tracking-tight">Photo analyze (iOS)</h2>
            <p className="text-base leading-relaxed">
              <strong>Motor Nameplate OCR</strong> and <strong>Panel Directory</strong> read photos with Apple
              Vision on this device by default. Optional <strong>Analyze</strong> POSTs an upright JPEG to{" "}
              <code className="font-mono text-[0.9em]">https://api.beckify.com/api/analyze-nameplate</code> or{" "}
              <code className="font-mono text-[0.9em]">https://api.beckify.com/api/analyze-panel</code> (or a
              HTTPS endpoint you enter) only when you tap the button. The Beckify API may forward that photo to
              OpenAI and/or Anthropic. The draft fills editable fields for you to review. Photos are not kept as
              images in Saved Jobs.
            </p>
          </section>

          <section className="space-y-3">
            <h2 className="font-display text-xl font-bold tracking-tight">Crew Talk (translation)</h2>
            <p className="text-base leading-relaxed">
              Crew Talk <strong>asks before</strong> anything leaves your phone. If you tap <strong>Allow</strong>,
              the words you translate go to <code className="font-mono text-[0.9em]">https://api.beckify.com</code>,
              which passes them to <strong>OpenAI</strong> to translate and <strong>ElevenLabs</strong> to say out
              loud. In Auto-detect, a short recording of your voice goes to OpenAI to be written out. Beckify does
              not keep the words or the recording. OpenAI and ElevenLabs handle them under their own terms.
            </p>
            <p className="text-base leading-relaxed">
              If you tap <strong>Don’t Allow</strong>, Crew Talk uses Apple’s translation and the phone’s own voice
              and sends nothing to Beckify, OpenAI, or ElevenLabs. You can change this at any time in Settings.
              With two phones linked in Conversation, the text you say or type passes through Beckify’s server to
              the other phone and is not saved. If you enter your own translation server in Advanced, lines go
              there instead.
            </p>
          </section>

          <section className="space-y-3">
            <h2 className="font-display text-xl font-bold tracking-tight">Drive and Map tabs</h2>
            <p className="text-base leading-relaxed">
              Drive shows readings from the Bluetooth OBD-II adapter you choose and from the phone’s own sensors.
              Car readings, trouble codes, trip summaries, and settings stay on the device. Trip summaries hold no
              places or routes. There is no account.
            </p>
            <p className="text-base leading-relaxed">
              With Location allowed, Drive sends your position, rounded to about 1 km, to{" "}
              <a className="text-[var(--accent)] underline-offset-4 hover:underline" href="https://open-meteo.com/en/terms">
                Open-Meteo
              </a>{" "}
              for air quality on every car and for weather on the Bolt EV and Bolt EUV. In poor air it also asks
              the US National Weather Service about smoke alerts. No car readings or identifiers are sent. You can
              turn off Air suggestions in Drive settings.
            </p>
            <p className="text-base leading-relaxed">
              Map searches, your starting point, and routes go to Apple Maps, not to Beckify. Searches and
              routes are forgotten when Beckify closes. Home, Work, and places you star are kept on your phone until
              you remove them.
            </p>
            <p className="text-base leading-relaxed">
              Say an address in CarPlay uses the microphone only after you tap Speak. Your phone writes out the
              words, or Apple does if your phone can’t. Beckify never receives them, and the sound is not kept.
            </p>
          </section>

          <section className="space-y-3">
            <h2 className="font-display text-xl font-bold tracking-tight">Beckify Drive (standalone app)</h2>
            <p className="text-base leading-relaxed">
              The standalone <strong>Beckify Drive</strong> app (bundle ID{" "}
              <code className="font-mono text-[0.9em]">com.beckify.drive</code>) is a separate App Store
              product from Beckify Toolbox. It connects to a Bluetooth LE OBD-II adapter you choose and shows
              readings on the phone and, when Apple has enabled the CarPlay entitlement, on the CarPlay screen.
              Vehicle readings, the last adapter, and planning numbers stay on the device. They are not uploaded.
              It is an enthusiast design aid, not a certified diagnostic tool.
            </p>
          </section>

          <section className="space-y-3">
            <h2 className="font-display text-xl font-bold tracking-tight">Kestrel Heavy (standalone iOS game)</h2>
            <p className="text-base leading-relaxed">
              The standalone <strong>Kestrel Heavy</strong> app (bundle ID{" "}
              <code className="font-mono text-[0.9em]">com.beckify.kestrelheavy</code>) is a separate App Store
              product from Beckify Toolbox. It is a Unity rocket game that plays offline and collects no data:
              progress and settings stay on the device, and it has no accounts, ads, analytics, or Game Center.
              Its own policy is at{" "}
              <a className="text-[var(--accent)] underline-offset-4 hover:underline" href="/games/kestrel-heavy/privacy/">
                beckify.com/games/kestrel-heavy/privacy
              </a>
              . A browser build is playable at{" "}
              <a className="text-[var(--accent)] underline-offset-4 hover:underline" href="/games/kestrel-heavy/">
                /games/kestrel-heavy
              </a>{" "}
              and is not part of the Toolbox catalog.
            </p>
          </section>

          <section className="space-y-3">
            <h2 className="font-display text-xl font-bold tracking-tight">What stays on the device</h2>
            <p className="text-base leading-relaxed">
              Named <strong>Saved Jobs</strong> are lightweight on-device notes (homework or field snapshots of
              calculator inputs/results or sensor numbers the user chooses to save). They use Apple’s{" "}
              <code className="font-mono text-[0.9em]">UserDefaults</code>. They are not a project gallery and
              are not uploaded. Deleting the app removes them, subject to the user’s device backup settings.
            </p>
          </section>

          <section className="space-y-3">
            <h2 className="font-display text-xl font-bold tracking-tight">Hosted calculation link</h2>
            <p className="text-base leading-relaxed">
              On Voltage Drop or Conduit Fill, <strong>Share</strong> can send a contractor or company name
              and that result snapshot to{" "}
              <code className="font-mono text-[0.9em]">https://api.beckify.com/api/share</code>. The page at{" "}
              <code className="font-mono text-[0.9em]">https://beckify.com/share/…</code> shows that name and
              the snapshot. Nothing is sent until you tap Share. Copy and Saved Jobs stay on the device.
              Optional tips in Settings are not required.
            </p>
          </section>

          <section className="space-y-3">
            <h2 className="font-display text-xl font-bold tracking-tight">Children’s privacy</h2>
            <p className="text-base leading-relaxed">
              Crew Talk includes optional Jobsite language, and Clean mode removes profanity, so the App Store
              sets the age rating. The app does not knowingly collect data from children.
            </p>
          </section>

          <section className="space-y-3">
            <h2 className="font-display text-xl font-bold tracking-tight">Changes</h2>
            <p className="text-base leading-relaxed">
              If this policy changes, the updated text will be published at{" "}
              <a className="text-[var(--accent)] underline-offset-4 hover:underline" href={PRIVACY_URL}>
                {PRIVACY_URL}
              </a>
              .
            </p>
          </section>

          <section className="space-y-3">
            <h2 className="font-display text-xl font-bold tracking-tight">Website toolbox photos (beckify.com)</h2>
            <p className="text-base leading-relaxed">
              This section describes the <strong>website</strong> toolbox at{" "}
              <a className="text-[var(--accent)] underline-offset-4 hover:underline" href={`${SITE_URL}/toolbox/`}>
                {SITE_URL}/toolbox/
              </a>
              .
            </p>
            <p className="text-base leading-relaxed">
              Motor nameplate and panel directory tools default to on-device Tesseract.js. Choosing a photo does
              not upload it. The image stays in the browser and is discarded on reset or when you leave the page.
            </p>
            <p className="text-base leading-relaxed">
              Optional <strong>Enhance with AI</strong> on the motor nameplate and panel directory tools uploads
              the photo only after you turn the toggle on and click Read. You may point that request at a HTTPS
              endpoint you control, or at the Beckify proxy when it is configured (
              <code className="font-mono text-[0.9em]">/api/analyze-nameplate</code>
              {" "}
              or{" "}
              <code className="font-mono text-[0.9em]">/api/analyze-panel</code>
              ). The Beckify proxy may forward that photo to OpenAI and/or Anthropic (the configured downstream
              vision providers). A personal API key stays in session storage on this device and is not sent to
              Beckify. The result is an assistive draft for you to review — not perfect OCR and not an AI
              electrician. NEC math and directory metrics still wait for the review checkbox.
            </p>
            <p className="text-base leading-relaxed">
              Megger TDR Analyzer is a cloud vision tool. Choosing a photo still does not upload it. The image
              leaves this device only when you click Analyze Trace (
              <code className="font-mono text-[0.9em]">/api/analyze-tdr</code>
              ). The Beckify proxy may forward that photo to OpenAI and/or Anthropic.
            </p>
          </section>

          <section className="space-y-3" id="website-comments">
            <h2 className="font-display text-xl font-bold tracking-tight">Website build-page comments (beckify.com)</h2>
            <p className="text-base leading-relaxed">
              The project build pages under{" "}
              <a className="text-[var(--accent)] underline-offset-4 hover:underline" href={`${SITE_URL}/projects/`}>
                {SITE_URL}/projects/
              </a>{" "}
              have an optional comment box. No account is needed and no email address is asked for or stored.
              If you post, the name you type (optional) and your comment text are sent to{" "}
              <code className="font-mono text-[0.9em]">https://api.beckify.com/api/comments</code> and kept until
              they are deleted. Comments are hidden until I approve them; I can delete any comment. Approved comments are public and show only the name and text you wrote, so please
              don’t include personal information.
            </p>
            <p className="text-base leading-relaxed">
              To limit spam, your IP address is turned into a one-way hash that lives only in server memory for
              a short time to count how many comments one connection sends. The raw IP address is not stored in
              the comment data. Comments are stored in a private GitHub repository that I control. Loading or
              posting comments sets no cookies and adds no analytics or ad trackers of its own; the comment box
              talks only to api.beckify.com. (Separately, the beckify.com website may use Google Analytics for
              aggregate page statistics; that is independent of comments.) As with any web request, the hosting provider’s infrastructure sees the IP
              address in transit. To have a comment removed, email the address below.
            </p>
          </section>

          <section className="space-y-3">
            <h2 className="font-display text-xl font-bold tracking-tight">Contact</h2>
            <p className="text-base leading-relaxed">
              Questions:{" "}
              <a className="text-[var(--accent)] underline-offset-4 hover:underline" href={`mailto:${CONTACT_EMAIL}`}>
                {CONTACT_EMAIL}
              </a>
            </p>
          </section>
        </article>
      </FadeIn>
    </Layout>
  );
}
