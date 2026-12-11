namespace IALsPizza.Models;

// Una riga piatta del risultato SQL (un prodotto di un ordine)
public record RigaCodaDb(
    int IdOrdine,
    string Tavolo,
    string Stato,
    DateTime DataCreazione,
    int Quantita,
    string Prodotto,
    string? Personalizzazioni);

// Un ordine con le sue righe già formattate per la cucina
public record OrdineCoda(
    int Numero,
    string Tavolo,
    string Stato,
    DateTime DataCreazione,
    IReadOnlyList<string> Righe);