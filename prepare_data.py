"""Prepare Shiny snapshots from the team's CSV and SQL dump without executing SQL.
Usage: python scripts/prepare_data.py --csv PATH --dump PATH [--summary PATH] [--diagram PATH]
Original inputs are copied unchanged to source/. The SQL parser accepts only literal
INSERT VALUES data and expected CREATE TABLE column declarations; it executes no dump commands.
"""
import argparse, collections, csv, hashlib, json, math, pathlib, re, shutil, sqlite3

ROOT=pathlib.Path(__file__).resolve().parents[1]
def missing(x):return x is None or x.strip().lower() in {'','na','n/a','null','nan'}
def read_csv(path):
    with path.open(encoding='utf-8-sig',newline='') as f:return list(csv.DictReader(f))
def write_csv(path,rows,fields):
    with path.open('w',encoding='utf-8',newline='') as f:
        w=csv.DictWriter(f,fieldnames=fields);w.writeheader();w.writerows(rows)
def parse_dump(path):
    s=path.read_text(encoding='utf-8-sig');con=sqlite3.connect(':memory:');schemas={}
    for m in re.finditer(r'CREATE TABLE `([^`]+)` \((.*?)\) ENGINE=.*?;',s,re.S):
        cols=re.findall(r'^  `([^`]+)`',m[2],re.M);schemas[m[1]]=cols
        quote=lambda v:'"'+v.replace('"','""')+'"'
        con.execute('CREATE TABLE '+quote(m[1])+' ('+','.join(quote(k)+' TEXT' for k in cols)+')')
    tuples=re.compile(r"\((?:'(?:\\.|''|[^'\\])*'|[^'()])*\)")
    fields=re.compile(r"'(?:\\.|''|[^'\\])*'|NULL|[-+]?(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?")
    def value(t):
        if t=='NULL':return None
        if t.startswith("'"):
            return re.sub(r'\\(.)',lambda m:{'n':'\n','r':'\r','t':'\t','0':'\0','Z':'\x1a'}.get(m[1],m[1]),t[1:-1].replace("''", "'"))
        return t
    counts=collections.Counter()
    for m in re.finditer(r'^INSERT INTO `([^`]+)` VALUES (.*);$',s,re.M):
        table=m[1];rows=[]
        for t in tuples.finditer(m[2]):
            row=[value(f[0]) for f in fields.finditer(t[0][1:-1])]
            if len(row)!=len(schemas[table]):raise ValueError('Unsupported INSERT shape in '+table)
            rows.append(row)
        con.executemany('INSERT INTO "'+table.replace('"','""')+'" VALUES ('+','.join('?' for _ in schemas[table])+')',rows);counts[table]+=len(rows)
    for i,(table,cols) in enumerate(schemas.items()):
        for j,col in enumerate(cols):con.execute('CREATE INDEX "ix'+str(i)+'_'+str(j)+'" ON "'+table+'" ("'+col+'")')
    return con,dict(counts)

def main():
    p=argparse.ArgumentParser();p.add_argument('--csv',required=True);p.add_argument('--dump',required=True);p.add_argument('--summary');p.add_argument('--diagram');args=p.parse_args()
    for d in ['source','data','results','figures']:(ROOT/d).mkdir(parents=True,exist_ok=True)
    manifest=[]
    for name in ['csv','dump','summary','diagram']:
        if getattr(args,name):
            src=pathlib.Path(getattr(args,name));dest=ROOT/'source'/src.name
            if src.resolve()!=dest.resolve():shutil.copyfile(src,dest)
            manifest.append({'file':src.name,'sha256':hashlib.sha256(dest.read_bytes()).hexdigest(),'bytes':dest.stat().st_size})
    rows=read_csv(pathlib.Path(args.csv));columns=list(rows[0]);assert len(rows)==len({r['analysis_id'] for r in rows}),'Duplicate analysis IDs'
    for r in rows:
        if not missing(r['p_value']):assert math.isfinite(float(r['p_value'])) and 0<=float(r['p_value'])<=1
    shutil.copyfile(args.csv,ROOT/'data/cleaned_data_complete.csv')
    con,counts=parse_dump(pathlib.Path(args.dump))
    def export(query,name):
        cur=con.execute(query);fields=[d[0] for d in cur.description];write_csv(ROOT/'data'/name,[dict(zip(fields,r)) for r in cur],fields)
    export('SELECT mouse_gene_accession_id,mouse_gene_symbol FROM "mouse gene"','gene_reference.csv')
    export('SELECT upper(p.parameter_stable_id) AS parameter_id,g.group_name FROM "parameter group" p JOIN "group" g USING(group_id)','parameter_groups.csv')
    export('SELECT upper(x.parameter_stable_id) AS parameter_id,p.procedure_name,p.procedure_description,p.is_mandatory FROM "parameter and procedure" x JOIN "procedure" p USING(procedure_id)','procedure_mapping.csv')
    export('SELECT h.mouse_gene_accession_id,h.human_gene_symbol,h.hgnc_id,d.do_term_id,d.do_term_name FROM "human gene" h JOIN "disease association" a USING(hgnc_id) JOIN "disease ontology term" d USING(do_term_id)','disease_links.csv')
    export('''SELECT p.mouse_gene_accession_id,p.mouse_gene_product_id,p.mouse_gene_product_name,a.annotation_id,a.go_term_id,t.go_aspect,a.qualifier,a.evidence_code,a.annotation_date,a.assigned_by,r.reference_code
    FROM "go annotation" a JOIN "mouse gene product" p USING(mouse_gene_product_id) JOIN "gene ontology term" t USING(go_term_id) JOIN "go annotation references" r USING(reference_id)''','go_annotations.csv')
    rawdb={r[0]:r for r in con.execute('SELECT analysis_id,pvalue,parameter_stable_id FROM "raw analysis data"')};csvmap={r['analysis_id']:r for r in rows}
    differences=[]
    for aid in sorted(csvmap.keys()|rawdb.keys()):
        a=csvmap.get(aid);b=rawdb.get(aid)
        if b is None:differences.append({'analysis_id':aid,'issue':'CSV_only','csv_p_value':a['p_value'],'database_p_value':None})
        elif a is None:differences.append({'analysis_id':aid,'issue':'database_only','csv_p_value':None,'database_p_value':b[1]})
        elif missing(a['p_value']) and not missing(b[1]):differences.append({'analysis_id':aid,'issue':'CSV_missing_but_database_numeric','csv_p_value':a['p_value'],'database_p_value':b[1]})
    write_csv(ROOT/'results/source_discrepancies.csv',differences,['analysis_id','issue','csv_p_value','database_p_value'])
    summary_issues=[]
    if args.summary:
        for r in read_csv(pathlib.Path(args.summary)):
            candidates=[x for x in rows if x['gene_symbol'].casefold()==r['mouse_gene_symbol'].casefold() and x['parameter_name']==r['parameter_name']]
            if not any(not missing(x['p_value']) and math.isclose(float(x['p_value']),float(r['pvalue']),rel_tol=1e-5,abs_tol=1e-10) for x in candidates):
                summary_issues.append({**r,'csv_p_values':' | '.join(x['p_value'] for x in candidates),'reason':'No matching nonmissing score in complete CSV'})
        write_csv(ROOT/'results/significant_summary_discrepancies.csv',summary_issues,['mouse_gene_symbol','parameter_name','pvalue','csv_p_values','reason'])
    ids={r['parameter_id'].upper() for r in rows if not missing(r['parameter_id'])};mapped={x[0].upper() for x in con.execute('SELECT parameter_stable_id FROM "parameter and procedure"')}
    canonical=collections.defaultdict(collections.Counter)
    for r in rows:
        if not missing(r['gene_symbol']):canonical[r['gene_accession_id']][r['gene_symbol']]+=1
    variants=[{'gene_accession_id':m,'observed_names':' | '.join(sorted(v)),'display_name':v.most_common(1)[0][0]} for m,v in canonical.items() if len(v)>1]
    write_csv(ROOT/'results/gene_name_variants.csv',variants,['gene_accession_id','observed_names','display_name'])
    audit={'csv_dimensions':[len(rows),len(columns)],'csv_missing':{k:sum(missing(r[k]) for r in rows) for k in columns},'invalid_p_values':0,'duplicate_analysis_ids':0,'valid_p':sum(not missing(r['p_value']) for r in rows),'nominal_p_lt_005':sum(not missing(r['p_value']) and float(r['p_value'])<.05 for r in rows),'supplied_zero_p_values':sum(not missing(r['p_value']) and float(r['p_value'])==0 for r in rows),'unique_mgi_genes':len(canonical),'dump_table_counts':counts,'source_difference_counts':dict(collections.Counter(r['issue'] for r in differences)),'unmatched_summary_rows':len(summary_issues),'procedure_mapping_matched_parameter_ids':len(ids&mapped),'gene_ids_with_name_variants':len(variants),'primary_source':'cleaned_data_complete.csv','supplied_p_adjustment_history':'unknown','sql_dump_executed':False}
    (ROOT/'results/input_audit.json').write_text(json.dumps(audit,indent=2),encoding='utf-8');(ROOT/'results/source_manifest.json').write_text(json.dumps(manifest,indent=2),encoding='utf-8')
    print(json.dumps(audit,indent=2));con.close()
if __name__=='__main__':main()
