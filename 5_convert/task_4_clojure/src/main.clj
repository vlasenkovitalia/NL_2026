(require '[clojure.xml :as xml] '[clojure.java.io :as io] '[clojure.string :as str])
(import '[java.nio.file Files Paths StandardOpenOption OpenOption]
        '[java.nio.charset StandardCharsets])

(def gpx-uri "http://www.topografix.com/GPX/1/1")

;; clojure.xml supplies qualified names and xmlns attributes. Resolve the
;; namespace using declarations inherited from the parent element.
(defn resolve-node [node inherited]
  (let [env (reduce-kv (fn [m k v]
                         (let [n (name k)]
                           (cond (= n "xmlns") (assoc m "" v)
                                 (str/starts-with? n "xmlns:") (assoc m (subs n 6) v)
                                 :else m))) inherited (or (:attrs node) {}))
        parts (str/split (name (:tag node)) #":" 2)
        [prefix local] (if (= 2 (count parts)) parts ["" (first parts)])]
    (assoc node :local local :uri (get env prefix)
           :content (mapv #(if (map? %) (resolve-node % env) %) (:content node)))))

(defn children [node local]
  (filter #(and (map? %) (= gpx-uri (:uri %)) (= local (:local %))) (:content node)))

(defn optional-text [node local]
  (if-let [child (first (children node local))]
    (str/trim (apply str (filter string? (:content child)))) ""))

(defn coordinate [node key minimum maximum]
  (let [raw (get (:attrs node) key)]
    (when (nil? raw) (throw (ex-info (str "Missing " (name key)) {})))
    (let [v (Double/parseDouble raw)]
      (when-not (and (Double/isFinite v) (<= minimum v maximum) (or (not= key :lon) (< v maximum)))
        (throw (ex-info (str "Invalid " (name key)) {})))
      raw)))

(defn csv-field [v]
  (if (re-find #"[,\"\r\n]" v)
    (str "\"" (str/replace v "\"" "\"\"") "\"") v))

(defn convert [input output]
  (let [root (with-open [in (io/input-stream input)]
               (resolve-node (xml/parse in xml/startparse-sax-safe) {}))]
    (when-not (and (= "gpx" (:local root)) (= gpx-uri (:uri root)) (= "1.1" (get-in root [:attrs :version])))
      (throw (ex-info "Expected GPX 1.1" {})))
    (let [rows (vec (for [track (children root "trk")
                          segment (children track "trkseg")
                          point (children segment "trkpt")]
                      [(coordinate point :lat -90 90) (coordinate point :lon -180 180)
                       (optional-text point "ele") (optional-text point "time")]))
          path (Paths/get output (make-array String 0))
          opts (into-array OpenOption [StandardOpenOption/CREATE_NEW StandardOpenOption/WRITE])]
      (with-open [writer (Files/newBufferedWriter path StandardCharsets/UTF_8 opts)]
        (.write writer "latitude,longitude,elevation,time\n")
        (doseq [row rows]
          (.write writer (str (str/join "," (map csv-field row)) "\n"))))
      (println (str "Converted track points: " (count rows))))))

(try
  (when-not (= 2 (count *command-line-args*))
    (throw (ex-info "Usage: clojure src/main.clj input.gpx output.csv" {})))
  (apply convert *command-line-args*)
  (catch Exception e
    (binding [*out* *err*] (println (str "Error: " (.getMessage e))))
    (System/exit 1)))
